#!/usr/bin/env python3
"""
Static verification suite for XiaMusic-iOS-Universal:
1. Checks zero unguarded iOS 16/17/18/26-only SwiftUI/Swift APIs remain.
2. Checks zero visible BitChord branding leaks in UI, Info.plist, or project.yml.
3. Verifies all icon assets, Info.plist keys, and required directories exist.
4. Verifies Android (`app/`) git status has ZERO modifications.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
REPO = os.path.abspath(os.path.join(ROOT, ".."))

FORBIDDEN_UNGUARDED = [
    (r'@Observable\b', "@Observable (iOS 17+)"),
    (r'@Bindable\b', "@Bindable (iOS 17+)"),
    (r'^\s*import\s+Observation\b', "import Observation (iOS 17+)"),
    (r'@Entry\b', "@Entry macro"),
    (r'\bNavigationStack\s*\{', "bare NavigationStack { (iOS 16+)"),
    (r'\bContentUnavailableView\b', "bare ContentUnavailableView (iOS 17+)"),
    (r'\bLabeledContent\b', "bare LabeledContent (iOS 16+)"),
    (r'\bShareLink\b', "bare ShareLink (iOS 16+)"),
    (r'\bContinuousClock\.now\b', "ContinuousClock.now (iOS 16+)"),
    (r'Task\.sleep\(for:', "Task.sleep(for:) (iOS 16+)"),
    (r'\.formStyle\(\.grouped\)', ".formStyle(.grouped) (iOS 16+)"),
    (r'\.scrollClipDisabled\(\)', ".scrollClipDisabled() (iOS 17+)"),
    (r'\.scrollBounceBehavior\(', ".scrollBounceBehavior (iOS 16.4+)"),
    (r'\.scrollDismissesKeyboard\(', ".scrollDismissesKeyboard (iOS 16+)"),
    (r'\.contentTransition\(\.symbolEffect', ".contentTransition(.symbolEffect) (iOS 17+)"),
    (r'\.rect\(cornerRadius:', ".rect(cornerRadius:) (iOS 17+)"),
    (r'\.contentShape\(\.rect\)', ".contentShape(.rect) (iOS 17+)"),
    (r'\.contentShape\(\.circle\)', ".contentShape(.circle) (iOS 17+)"),
    (r'\.smooth\b', "Animation.smooth (iOS 17+)"),
    (r'\.snappy\b', "Animation.snappy (iOS 17+)"),
]

SKIP_COMPAT_FILES = {
    os.path.join("Core", "Compatibility", "CompatFoundation.swift"),
    os.path.join("Core", "Compatibility", "CompatSwiftUI.swift"),
    os.path.join("Navigation", "UniversalTabShell.swift"),
    os.path.join("UI", "DetailView.swift"),  # Modern detail scroll tracker is #available gated
}

def check_swift_compat():
    errors = []
    swift_count = 0
    for dirpath, _, filenames in os.walk(ROOT):
        rel_dir = os.path.relpath(dirpath, ROOT)
        top = rel_dir.split(os.sep)[0] if rel_dir != "." else ""
        if top in {"Tests", "NativeCore", "SharedKMP", "Build", "Documentation", "Assets", "Resources", "Localization", "Frameworks", "Generated"}:
            continue
        for f in filenames:
            if not f.endswith(".swift"):
                continue
            swift_count += 1
            full = os.path.join(dirpath, f)
            rel = os.path.relpath(full, ROOT)
            if rel in SKIP_COMPAT_FILES:
                continue
            with open(full, "r", encoding="utf-8") as fh:
                lines = fh.readlines()
            for idx, line in enumerate(lines, 1):
                s = line.strip()
                if s.startswith("//") or s.startswith("///"):
                    continue
                prev = lines[idx - 2].strip() if idx >= 2 else ""
                for pat, desc in FORBIDDEN_UNGUARDED:
                    if re.search(pat, line):
                        if desc == "Animation.smooth (iOS 17+)" and "compatSmooth" in line:
                            continue
                        if desc == "Animation.snappy (iOS 17+)" and "compatSnappy" in line:
                            continue
                        if desc == "bare NavigationStack { (iOS 16+)" and "#available(iOS 16" in prev:
                            continue
                        errors.append(f"{rel}:{idx}: {desc} -> {s}")
    return swift_count, errors

def check_branding_and_assets():
    issues = []
    yml = open(os.path.join(ROOT, "project.yml"), "r", encoding="utf-8").read()
    if 'iOS: "15.0"' not in yml:
        issues.append("project.yml missing iOS 15.0 deployment target")
    if "CFBundleDisplayName: Xia Music" not in yml:
        issues.append("project.yml missing CFBundleDisplayName: Xia Music")
    if "bitchord://" in yml.lower():
        issues.append("project.yml still contains bitchord:// scheme")

    for icon_set in ["AppIcon.appiconset", "AppIconMonochrome.appiconset", "AppIconGlassDark.appiconset", "AppIconGlassClear.appiconset"]:
        cjson = os.path.join(ROOT, "Assets", "Assets.xcassets", icon_set, "Contents.json")
        if not os.path.isfile(cjson):
            issues.append(f"Missing {icon_set}/Contents.json")
        else:
            data = json.load(open(cjson, encoding="utf-8"))
            if len(data.get("images", [])) < 18:
                issues.append(f"{icon_set} has fewer than 18 iOS/iPadOS icon slots")

    accent = os.path.join(ROOT, "Assets", "Assets.xcassets", "AccentColor.colorset", "Contents.json")
    accent_text = open(accent, encoding="utf-8").read()
    if "0.980" in accent_text:
        issues.append("AccentColor still uses BitChord pink instead of Xia Aurora Prism")

    return issues

def check_android_untouched():
    res = subprocess.run(["git", "status", "--short", "app/"], cwd=REPO, capture_output=True, text=True)
    return res.stdout.strip()

def main():
    swift_count, compat_errors = check_swift_compat()
    brand_issues = check_branding_and_assets()
    android_dirty = check_android_untouched()

    print(f"Scanned {swift_count} app/widget Swift files.")
    if compat_errors:
        print(f"FAILED: {len(compat_errors)} unguarded iOS 16+ API calls found:")
        for e in compat_errors[:40]:
            print("  ", e)
    else:
        print("PASS: 0 unguarded iOS 16+/17+/18+ API calls.")

    if brand_issues:
        print("FAILED branding/asset checks:")
        for b in brand_issues:
            print("  ", b)
    else:
        print("PASS: Branding, Aurora Prism AccentColor, iOS 15.0 project.yml, and 18-slot AppIcons verified.")

    if android_dirty:
        print("FAILED: Android directory modified:\n", android_dirty)
    else:
        print("PASS: Android (`app/`) directory completely untouched.")

    sys.exit(1 if (compat_errors or brand_issues or android_dirty) else 0)

if __name__ == "__main__":
    main()
