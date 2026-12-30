#!/usr/bin/env python3
"""
Deterministic iOS 15.0+ compatibility & Xia Music branding migration script
for XiaMusic-iOS-Universal Swift sources.
"""
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SKIP_DIRS = {"Tests", "NativeCore", "SharedKMP", "Core", "Build", "Documentation", "Assets", "Resources", "Localization", "Frameworks", "Generated"}

def iter_swift_files():
    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel = os.path.relpath(dirpath, ROOT)
        top = rel.split(os.sep)[0] if rel != "." else ""
        if top in SKIP_DIRS:
            continue
        for f in filenames:
            if f.endswith(".swift"):
                yield os.path.join(dirpath, f)

def convert_observable_classes(text: str) -> str:
    if "@Observable" not in text:
        return text

    lines = text.splitlines(keepends=True)
    out = []
    i = 0
    in_observable = False
    class_brace_depth = 0
    pending_ignored = False

    while i < len(lines):
        line = lines[i]
        stripped = line.strip()

        # Strip `import Observation`
        if stripped == "import Observation":
            i += 1
            continue

        # Detect `@Observable` line (either alone or inline with class declaration)
        if not in_observable and re.search(r'(^|\s)@Observable(\s|$)', stripped):
            line_clean = re.sub(r'@Observable\s*', '', line)
            # Check if class declaration is on same line or next line
            if "class " in line_clean:
                line_clean = add_observable_object_conformance(line_clean)
                in_observable = True
                class_brace_depth = line_clean.count("{") - line_clean.count("}")
                out.append(line_clean)
                i += 1
                continue
            else:
                if line_clean.strip():
                    out.append(line_clean)
                i += 1
                if i < len(lines):
                    next_line = add_observable_object_conformance(lines[i])
                    in_observable = True
                    class_brace_depth = next_line.count("{") - next_line.count("}")
                    out.append(next_line)
                    i += 1
                continue

        if in_observable:
            if "@ObservationIgnored" in line:
                line = re.sub(r'@ObservationIgnored\s*', '', line)
                pending_ignored = True
                if not line.strip():
                    i += 1
                    continue

            # Only publish direct stored var properties at depth 1
            if class_brace_depth == 1 and not pending_ignored:
                m = re.match(
                    r'^(\s*)((?:private\(set\)|fileprivate\(set\)|internal\(set\)|public\s+|internal\s+|private\s+|fileprivate\s+|weak\s+|unowned\s+)*)(var\s+[A-Za-z_][A-Za-z0-9_]*\b)(.*)$',
                    line.rstrip("\r\n"),
                )
                if m:
                    indent, mods, var_part, rest = m.groups()
                    is_static = "static " in mods or "class " in mods
                    # Heuristic: computed property has `{` without `=` before it (or `willSet`/`didSet` has `=`)
                    has_eq = "=" in rest.split("{")[0]
                    has_brace = "{" in rest
                    is_computed = has_brace and not has_eq and "didSet" not in rest and "willSet" not in rest
                    if not is_static and not is_computed and not line.lstrip().startswith("@"):
                        # Avoid double @Published and avoid publishing `var body:`
                        if not var_part.startswith("var body"):
                            line = f"{indent}@Published {mods}{var_part}{rest}\n"

            pending_ignored = False
            class_brace_depth += line.count("{") - line.count("}")
            if class_brace_depth <= 0:
                in_observable = False
                class_brace_depth = 0

        out.append(line)
        i += 1

    return "".join(out)

def add_observable_object_conformance(decl_line: str) -> str:
    if "ObservableObject" in decl_line:
        return decl_line
    # Match `class Name: Super, Proto {` or `class Name {`
    if "{" in decl_line:
        head, tail = decl_line.split("{", 1)
        head_r = head.rstrip()
        if ":" in head_r:
            return f"{head_r}, ObservableObject {{{tail}"
        else:
            return f"{head_r}: ObservableObject {{{tail}"
    else:
        head_r = decl_line.rstrip()
        if ":" in head_r:
            return f"{head_r}, ObservableObject\n"
        else:
            return f"{head_r}: ObservableObject\n"

def transform_swift(text: str, rel_path: str) -> str:
    # 1. Observable -> ObservableObject
    text = convert_observable_classes(text)

    # 2. @Environment(Type.self) -> @EnvironmentObject
    # Special handling for optional PlaybackController? in 3 NowPlaying files
    text = re.sub(
        r'@Environment\(PlaybackController\.self\)\s+private\s+var\s+controller:\s*PlaybackController\?',
        '@ObservedObject private var controller = AppServices.shared.controller',
        text,
    )
    text = re.sub(
        r'@Environment\(([A-Za-z0-9_]+)\.self\)\s+((?:private|fileprivate|internal)?\s*var\s+[A-Za-z0-9_]+)',
        r'@EnvironmentObject \2: \1',
        text,
    )

    # 3. .environment(obj) -> .environmentObject(obj) (not keypaths starting with `\`)
    text = re.sub(
        r'\.environment\((?!\\)([A-Za-z_][A-Za-z0-9_\.]*)\)',
        r'.environmentObject(\1)',
        text,
    )

    # 4. @Bindable -> @ObservedObject
    text = re.sub(r'@Bindable\s+var\s+appModel\s*=\s*appModel\s*\n', '', text)
    text = re.sub(r'@Bindable\s+var\s+', '@ObservedObject var ', text)
    text = re.sub(r'\bBindable\(([^)]+)\)\.([A-Za-z0-9_]+)', r'$\1.\2', text)

    # 5. @State private var x = SomeClass(...) for ObservableObject owners -> @StateObject
    state_obj_types = [
        "PlaybackController", "AppModel", "AuthController", "ToastCenter",
        "FeedLoader", "RowSelection", "PageHistories", "PathNavigator",
        "MacNavigator", "ArtworkBlendModel", "LyricsTranslator",
        "MixPulse", "VisualMixCoordinator", "RecapMusic", "DetailPageModel",
        "SearchModel", "HomeChipState", "MoodGenreLoader", "SpotifyPlaybackSession",
        "QueueSelectionState", "QueueUndoManager", "VideoSideController",
        "SidebarSelectionGuard",
    ]
    for ty in state_obj_types:
        text = re.sub(
            rf'@State\s+((?:private\s+|fileprivate\s+)?)var\s+([A-Za-z0-9_]+)\s*=\s*(AppServices\.shared\.[A-Za-z0-9_]+|{ty}\b[^=\n]*)',
            r'@StateObject \1var \2 = \3',
            text,
        )

    # Also convert singleton `@State private var x = Foo.shared` -> `@ObservedObject private var x = Foo.shared`
    singleton_types = [
        "UpdateChecker", "WhatsNewCenter", "PartyStore", "AutomixModelStore",
        "LocalLibrary", "DownloadStore", "AudioRouteState", "SMBStore",
        "WebDavStore", "NetworkQuality", "AppRenewal",
    ]
    for ty in singleton_types:
        text = re.sub(
            rf'@State\s+((?:private\s+|fileprivate\s+)?)var\s+([A-Za-z0-9_]+)\s*=\s*{ty}\.shared\b',
            rf'@ObservedObject \1var \2 = {ty}.shared',
            text,
        )

    # 6. Task.sleep(for: ...) -> Task.compatSleep(...)
    text = re.sub(r'Task\.sleep\(for:\s*\.seconds\(([^)]+)\)\)', r'Task.compatSleep(seconds: \1)', text)
    text = re.sub(r'Task\.sleep\(for:\s*\.milliseconds\(([^)]+)\)\)', r'Task.compatSleep(milliseconds: \1)', text)

    # 7. ContinuousClock -> CompatInstant
    text = text.replace("ContinuousClock.now", "CompatInstant.now")
    text = re.sub(r'(\w+)\.duration\(to:\s*\.now\)', r'\1.elapsedDescription()', text)

    # 8. Two-param onChange -> compatOnChange
    text = re.sub(
        r'\.onChange\(of:\s*([^\)]+)\)\s*\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*,\s*([A-Za-z_][A-Za-z0-9_]*)\s+in',
        r'.compatOnChange(of: \1) { \2, \3 in',
        text,
    )

    # 9. NavigationStack, ContentUnavailableView, LabeledContent, ShareLink, AnyShape
    text = re.sub(r'\bNavigationStack\s*\{', 'CompatNavigationStack {', text)
    text = text.replace("ContentUnavailableView", "CompatContentUnavailableView")
    text = re.sub(r'\bLabeledContent\b', 'CompatLabeledContent', text)
    text = re.sub(r'\bShareLink\b', 'CompatShareLink', text)
    text = re.sub(r'\bAnyShape\b', 'CompatAnyShape', text)

    # 10. View modifiers
    text = text.replace(".formStyle(.grouped)", ".compatGroupedForm()")
    text = text.replace(".scrollClipDisabled()", ".compatScrollClipDisabled()")
    text = text.replace(".scrollBounceBehavior(.basedOnSize)", ".compatScrollBounceBasedOnSize()")
    text = text.replace(".scrollDismissesKeyboard(.interactively)", ".compatScrollDismissesKeyboardInteractively()")
    text = text.replace(".scrollIndicators(.hidden)", ".compatScrollIndicatorsHidden()")
    text = text.replace(".presentationDetents([.medium, .large])", ".compatMediumAndLargeDetents()")
    text = text.replace(".presentationDetents([.medium])", ".compatMediumDetent()")
    text = text.replace(".presentationDragIndicator(.visible)", "")
    text = text.replace(".contentTransition(.symbolEffect(.replace))", ".compatSymbolReplaceTransition()")
    text = text.replace(".contentTransition(.numericText())", ".compatNumericTextTransition()")
    text = text.replace(".scrollContentBackground(.hidden)", ".compatScrollContentBackgroundHidden()")
    text = text.replace(".toolbar(.hidden, for: .navigationBar)", ".compatHideNavigationBar()")
    text = text.replace(".onGeometryChange(for:", ".compatOnGeometryChange(for:")
    text = text.replace(".presentationBackground(.clear)", ".compatPresentationBackgroundClear()")
    text = text.replace(".toolbarBackground(.hidden, for: .navigationBar)", ".compatToolbarBackgroundHidden()")
    text = re.sub(r'\.navigationDestination\(item:\s*([^,]+),', r'.compatNavigationDestination(item: \1,', text)

    # 11. iOS 17+ Shape static shorthands
    text = re.sub(r'\.rect\(cornerRadius:\s*([^,\)]+),\s*style:\s*\.continuous\)', r'RoundedRectangle(cornerRadius: \1, style: .continuous)', text)
    text = re.sub(r'\.rect\(cornerRadius:\s*([^\)]+)\)', r'RoundedRectangle(cornerRadius: \1, style: .continuous)', text)
    text = text.replace(".contentShape(.rect)", ".contentShape(Rectangle())")
    text = text.replace(".contentShape(.circle)", ".contentShape(Circle())")
    text = text.replace("in: .capsule", "in: Capsule()")
    text = text.replace("in: .circle", "in: Circle()")

    # 12. Branding cleanups (URL schemes, defaults keys, identifiers)
    text = text.replace("bitchord://", "xiamusic://")
    text = text.replace('"bitchord.selectedTab"', '"xiamusic.selectedTab"')
    text = text.replace('"bitchord.library.overview"', '"xiamusic.library.overview"')
    text = text.replace('"bitchord.sidebar.', '"xiamusic.sidebar.')

    return text

def main():
    changed = 0
    for path in iter_swift_files():
        rel = os.path.relpath(path, ROOT)
        with open(path, "r", encoding="utf-8") as fh:
            orig = fh.read()
        updated = transform_swift(orig, rel)
        if updated != orig:
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(updated)
            changed += 1
    print(f"Migrated {changed} Swift files for iOS 15.0+ compatibility & Xia Music branding.")

if __name__ == "__main__":
    main()
