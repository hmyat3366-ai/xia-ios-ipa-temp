import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Navigation Bridges (iOS 15.0+)

/// Uses `NavigationStack` on iOS 16+ and `NavigationView` (`.stack`) on iOS 15.
struct CompatNavigationStack<Content: View>: View {
    @ViewBuilder let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack { content() }
        } else {
            NavigationView { content() }
                .navigationViewStyle(.stack)
        }
    }
}

/// Uses `NavigationSplitView` on iOS 16+ and two-column `NavigationView` on iPadOS 15.
struct CompatNavigationSplitView<Sidebar: View, Detail: View>: View {
    @ViewBuilder let sidebar: () -> Sidebar
    @ViewBuilder let detail: () -> Detail

    init(@ViewBuilder sidebar: @escaping () -> Sidebar, @ViewBuilder detail: @escaping () -> Detail) {
        self.sidebar = sidebar
        self.detail = detail
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationSplitView(columnVisibility: .constant(.all)) {
                sidebar()
            } detail: {
                detail()
            }
        } else {
            NavigationView {
                sidebar()
                detail()
            }
            .navigationViewStyle(.columns)
        }
    }
}

// MARK: - UI Component Bridges (iOS 15.0+)

struct CompatLabeledContent<Label: View, Content: View>: View {
    let label: () -> Label
    let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.content = content
        self.label = label
    }

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) where Label == Text {
        self.label = { Text(title) }
        self.content = content
    }

    init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) where Label == Text {
        self.label = { Text(titleKey) }
        self.content = content
    }

    init(_ title: String, value: String) where Label == Text, Content == Text {
        self.label = { Text(title) }
        self.content = { Text(value).foregroundColor(.secondary) }
    }

    init(_ titleKey: LocalizedStringKey, value: String) where Label == Text, Content == Text {
        self.label = { Text(titleKey) }
        self.content = { Text(value).foregroundColor(.secondary) }
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            LabeledContent { content() } label: { label() }
        } else {
            HStack(spacing: 8) {
                label()
                Spacer(minLength: 8)
                content()
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

struct CompatContentUnavailableView: View {
    let title: LocalizedStringKey
    let systemImage: String
    let descriptionText: Text?

    init(_ title: LocalizedStringKey, systemImage: String, description: Text? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.descriptionText = description
    }

    static func search(text: String) -> CompatContentUnavailableView {
        CompatContentUnavailableView(
            "No Results for \"\(text)\"",
            systemImage: "magnifyingglass",
            description: Text("Check the spelling or try a new search.")
        )
    }

    var body: some View {
        if #available(iOS 17.0, *) {
            if let descriptionText {
                ContentUnavailableView(title, systemImage: systemImage, description: descriptionText)
            } else {
                ContentUnavailableView(title, systemImage: systemImage)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 40, weight: .light))
                    .foregroundColor(.secondary)
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                if let descriptionText {
                    descriptionText
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Snapshot Renderer (iOS 15+ fallback for ImageRenderer)

#if canImport(UIKit)
@MainActor
enum CompatImageRenderer {
    static func render<V: View>(_ view: V, size: CGSize? = nil, scale: CGFloat = UIScreen.main.scale) -> UIImage? {
        if #available(iOS 16.0, *) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            if let size { renderer.proposedSize = ProposedViewSize(size) }
            return renderer.uiImage
        } else {
            let controller = UIHostingController(rootView: view)
            let targetSize = size ?? controller.sizeThatFits(in: CGSize(width: 1080, height: 1920))
            controller.view.bounds = CGRect(origin: .zero, size: targetSize)
            controller.view.backgroundColor = .clear
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            format.opaque = false
            return UIGraphicsImageRenderer(size: targetSize, format: format).image { ctx in
                controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
            }
        }
    }
}
#endif

// MARK: - View Modifiers (iOS 15.0+ safe wrappers)

private struct CompatOnChangeModifier<Value: Equatable>: ViewModifier {
    let value: Value
    let initial: Bool
    let action: (Value, Value) -> Void
    @State private var previous: Value
    @State private var didFireInitial = false

    init(value: Value, initial: Bool = false, action: @escaping (Value, Value) -> Void) {
        self.value = value
        self.initial = initial
        self.action = action
        _previous = State(initialValue: value)
    }

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.onChange(of: value, initial: initial) { oldValue, newValue in
                action(oldValue, newValue)
            }
        } else {
            content
                .onAppear {
                    if initial, !didFireInitial {
                        didFireInitial = true
                        action(value, value)
                    }
                }
                .onChange(of: value) { newValue in
                    let oldValue = previous
                    previous = newValue
                    action(oldValue, newValue)
                }
        }
    }
}

private struct CompatItemDestinationModifier<Item: Identifiable & Hashable, Dest: View>: ViewModifier {
    @Binding var item: Item?
    let destination: (Item) -> Dest

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.navigationDestination(item: $item, destination: destination)
        } else {
            content.background {
                NavigationLink(
                    isActive: Binding(
                        get: { item != nil },
                        set: { if !$0 { item = nil } }
                    ),
                    destination: {
                        if let current = item { destination(current) }
                    },
                    label: { EmptyView() }
                )
                .hidden()
            }
        }
    }
}

extension View {
    func compatOnChange<Value: Equatable>(
        of value: Value,
        initial: Bool = false,
        perform action: @escaping (Value, Value) -> Void
    ) -> some View {
        modifier(CompatOnChangeModifier(value: value, initial: initial, action: action))
    }

    @ViewBuilder
    func compatGroupedForm() -> some View {
        if #available(iOS 16.0, *) {
            self.formStyle(.grouped)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatScrollClipDisabled() -> some View {
        if #available(iOS 17.0, *) {
            self.scrollClipDisabled()
        } else {
            self
        }
    }

    @ViewBuilder
    func compatScrollBounceBasedOnSize() -> some View {
        if #available(iOS 16.4, *) {
            self.scrollBounceBehavior(.basedOnSize)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatScrollDismissesKeyboardInteractively() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatScrollIndicatorsHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollIndicators(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatMediumAndLargeDetents() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatMediumDetent() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatSymbolReplaceTransition() -> some View {
        if #available(iOS 17.0, *) {
            self.contentTransition(.symbolEffect(.replace))
        } else {
            self
        }
    }

    @ViewBuilder
    func compatNumericTextTransition() -> some View {
        if #available(iOS 16.0, *) {
            self.contentTransition(.numericText())
        } else {
            self
        }
    }

    @ViewBuilder
    func compatFontWeight(_ weight: Font.Weight) -> some View {
        if #available(iOS 16.0, *) {
            self.fontWeight(weight)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatToolbarBackgroundHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbarBackground(.hidden, for: .navigationBar)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatPresentationBackgroundClear() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationBackground(.clear)
        } else {
            self
        }
    }

    func compatNavigationDestination<Item: Identifiable & Hashable, Dest: View>(
        item: Binding<Item?>,
        @ViewBuilder destination: @escaping (Item) -> Dest
    ) -> some View {
        modifier(CompatItemDestinationModifier(item: item, destination: destination))
    }
}

// MARK: - Additional iOS 15.0+ Compatibility Bridges

struct CompatAnyShape: Shape {
    private let builder: @Sendable (CGRect) -> Path

    init<S: Shape>(_ shape: S) {
        self.builder = { rect in shape.path(in: rect) }
    }

    func path(in rect: CGRect) -> Path {
        builder(rect)
    }
}

/// iOS 15.0+ ShareLink equivalent backed by UIActivityViewController on iOS 15.
struct CompatShareLink<Label: View>: View {
    let items: [Any]
    let subject: String?
    @ViewBuilder let label: () -> Label

    init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: @escaping () -> Label) {
        self.items = [item]
        self.subject = nil
        self.label = label
    }

    init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: @escaping () -> Label) {
        self.items = [item]
        self.subject = nil
        self.label = label
    }

    init(_ titleKey: LocalizedStringKey, item: URL) where Label == SwiftUI.Label<Text, Image> {
        self.items = [item]
        self.subject = nil
        self.label = { SwiftUI.Label(titleKey, systemImage: "square.and.arrow.up") }
    }

    init(items: [Any], subject: String? = nil, @ViewBuilder label: @escaping () -> Label) {
        self.items = items
        self.subject = subject
        self.label = label
    }

    var body: some View {
        Button {
            #if canImport(UIKit)
            let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
            if let subject { vc.setValue(subject, forKey: "subject") }
            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
                var top = root
                while let presented = top.presentedViewController { top = presented }
                if let popover = vc.popoverPresentationController {
                    popover.sourceView = top.view
                    popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
                }
                top.present(vc, animated: true)
            }
            #endif
        } label: {
            label()
        }
    }
}

private struct CompatGeometryPreferenceKey<T: Equatable>: PreferenceKey {
    static var defaultValue: T? { nil }
    static func reduce(value: inout T?, nextValue: () -> T?) {
        if let next = nextValue() { value = next }
    }
}

extension View {
    func compatOnGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (GeometryProxy) -> T,
        action: @escaping (T) -> Void
    ) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear
                    .preference(key: CompatGeometryPreferenceKey<T>.self, value: transform(proxy))
            }
        )
        .onPreferenceChange(CompatGeometryPreferenceKey<T>.self) { value in
            if let value { action(value) }
        }
    }

    @ViewBuilder
    func compatScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatHideNavigationBar() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(.hidden, for: .navigationBar)
        } else {
            self.navigationBarHidden(true)
        }
    }

    @ViewBuilder
    func compatHideTabBar(_ hidden: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(hidden ? .hidden : .automatic, for: .tabBar)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatNavigationBarBackButtonHidden(_ hidden: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.navigationBarBackButtonHidden(hidden)
        } else {
            self.navigationBarBackButtonHidden(hidden)
        }
    }

    @ViewBuilder
    func compatZoomTransition(sourceID: some Hashable, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            self.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }

    @ViewBuilder
    func compatMatchedTransitionSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            self.matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

// MARK: - Sheet Detents & Sensory Feedback (iOS 15.0+ safe)

enum CompatSheetDetent: Hashable, Sendable {
    case medium
    case large
}

private struct CompatMediumLargeDetentsModifier: ViewModifier {
    @Binding var selection: CompatSheetDetent

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content
                .presentationDetents(
                    [.medium, .large],
                    selection: Binding(
                        get: { selection == .large ? .large : .medium },
                        set: { selection = ($0 == .large) ? .large : .medium }
                    )
                )
                .presentationDragIndicator(.visible)
        } else {
            content
        }
    }
}

extension View {
    func compatMediumAndLargeDetents(selection: Binding<CompatSheetDetent>) -> some View {
        modifier(CompatMediumLargeDetentsModifier(selection: selection))
    }

    @ViewBuilder
    func compatHeightDetent(_ height: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.height(height)])
                .presentationDragIndicator(.visible)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatFractionOrLargeDetent(_ fraction: Double) -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.fraction(fraction), .large])
                .presentationDragIndicator(.visible)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatLargeDetent() -> some View {
        if #available(iOS 16.0, *) {
            self.presentationDetents([.large])
        } else {
            self
        }
    }

    @ViewBuilder
    func compatPresentationThickMaterial() -> some View {
        if #available(iOS 16.4, *) {
            self.presentationBackground(.thickMaterial)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatSelectionHaptic<T: Equatable>(trigger: T) -> some View {
        if #available(iOS 17.0, *) {
            self.sensoryFeedback(.selection, trigger: trigger)
        } else {
            self
        }
    }
}

// MARK: - Animation & Scroll Compatibility (iOS 15.0+)

extension Animation {
    static func compatSmooth(duration: Double = 0.35) -> Animation {
        if #available(iOS 17.0, *) {
            return .smooth(duration: duration)
        } else {
            return .easeInOut(duration: duration)
        }
    }

    static func compatSnappy(duration: Double = 0.25) -> Animation {
        if #available(iOS 17.0, *) {
            return .snappy(duration: duration)
        } else {
            return .spring(response: max(0.18, duration), dampingFraction: 0.86)
        }
    }
}

extension View {
    @ViewBuilder
    func compatScrollContentMargins(_ edges: Edge.Set, _ length: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            self.contentMargins(edges, length, for: .scrollContent)
        } else {
            self.padding(edges, length)
        }
    }

    @ViewBuilder
    func compatViewAlignedScrollTargetLayout() -> some View {
        if #available(iOS 17.0, *) {
            self.scrollTargetLayout()
        } else {
            self
        }
    }

    @ViewBuilder
    func compatViewAlignedScrollBehavior() -> some View {
        if #available(iOS 17.0, *) {
            self.scrollTargetBehavior(.viewAligned)
        } else {
            self
        }
    }
}

extension View {
    @ViewBuilder
    func compatScrollDisabled(_ disabled: Bool = true) -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDisabled(disabled)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatButtonMenuStyle() -> some View {
        if #available(iOS 16.0, *) {
            self.menuStyle(.button)
        } else {
            self.menuStyle(.borderlessButton)
        }
    }

    @ViewBuilder
    func compatPersistentSystemOverlaysHidden(_ hidden: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.persistentSystemOverlays(hidden ? .hidden : .automatic)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatFocusable(_ isFocusable: Bool, focused: FocusState<Bool>.Binding) -> some View {
        if #available(iOS 17.0, *) {
            self.focusable(isFocusable)
                .focusEffectDisabled()
                .focused(focused)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatMenuOrderFixed() -> some View {
        if #available(iOS 16.0, *) {
            self.menuOrder(.fixed)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatSelectionDisabled(_ disabled: Bool = true) -> some View {
        if #available(iOS 17.0, *) {
            self.selectionDisabled(disabled)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatToolbarTitleDisplayModeInline() -> some View {
        if #available(iOS 17.0, *) {
            self.toolbarTitleDisplayMode(.inline)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatStretchyPullVisualEffect() -> some View {
        if #available(iOS 17.0, *) {
            self.visualEffect { content, proxy in
                let pull = max(0, proxy.frame(in: .scrollView).minY)
                return content.scaleEffect(1 + pull / max(proxy.size.height, 1), anchor: .bottom)
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func compatTracking(_ tracking: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            self.tracking(tracking)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatOpacityTransition() -> some View {
        if #available(iOS 16.0, *) {
            self.contentTransition(.opacity)
        } else {
            self
        }
    }

    @ViewBuilder
    func compatNumericTextTransition(value: Double) -> some View {
        if #available(iOS 17.0, *) {
            self.contentTransition(.numericText(value: value))
        } else {
            self
        }
    }

    @ViewBuilder
    func compatLineLimit(_ limit: Int, reservesSpace: Bool) -> some View {
        if #available(iOS 16.0, *) {
            self.lineLimit(limit, reservesSpace: reservesSpace)
        } else {
            self.lineLimit(limit)
        }
    }

    @ViewBuilder
    func compatOnEscapeKeyPress(_ action: @escaping () -> Bool) -> some View {
        if #available(iOS 17.0, *) {
            self.onKeyPress(.escape, phases: .down) { _ in
                action() ? .handled : .ignored
            }
        } else {
            self
        }
    }

    @ViewBuilder
    func compatNamedCoordinateSpace(_ name: String) -> some View {
        if #available(iOS 17.0, *) {
            self.coordinateSpace(.named(name))
        } else {
            self.coordinateSpace(name: name)
        }
    }

    @ViewBuilder
    func compatOnTapInSpace(_ name: String, perform action: @escaping (CGPoint) -> Void) -> some View {
        if #available(iOS 16.0, *) {
            self.onTapGesture(coordinateSpace: .named(name), perform: action)
        } else {
            self.onTapGesture { action(.zero) }
        }
    }

    @ViewBuilder
    func compatPinchToFillGesture(onScale: @escaping (CGFloat) -> Void) -> some View {
        if #available(iOS 17.0, *) {
            self.simultaneousGesture(
                MagnifyGesture().onEnded { value in onScale(value.magnification) }
            )
        } else {
            self.simultaneousGesture(
                MagnificationGesture().onEnded { scale in onScale(scale) }
            )
        }
    }

    @ViewBuilder
    func compatAnimatedOpacity(_ opacity: Double, duration: Double = 0.4) -> some View {
        if #available(iOS 17.0, *) {
            self.animation(.easeInOut(duration: duration)) { $0.opacity(opacity) }
        } else {
            self.opacity(opacity).animation(.easeInOut(duration: duration), value: opacity)
        }
    }

    @ViewBuilder
    func compatContextMenuWithPreview<Menu: View, Preview: View>(
        @ViewBuilder menu: () -> Menu,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        if #available(iOS 16.0, *) {
            self.contextMenu(menuItems: menu, preview: preview)
        } else {
            self.contextMenu(menuItems: menu)
        }
    }
}

struct CompatAdaptiveFit<Primary: View, Fallback: View>: View {
    let axis: Axis.Set
    @ViewBuilder let primary: () -> Primary
    @ViewBuilder let fallback: () -> Fallback

    init(
        in axis: Axis.Set = .horizontal,
        @ViewBuilder primary: @escaping () -> Primary,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.axis = axis
        self.primary = primary
        self.fallback = fallback
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            ViewThatFits(in: axis) {
                primary()
                fallback()
            }
        } else {
            fallback()
        }
    }
}

struct CompatAxisSwitch<Content: View>: View {
    let horizontal: Bool
    var hAlignment: VerticalAlignment = .center
    var vAlignment: HorizontalAlignment = .center
    var hSpacing: CGFloat = 16
    var vSpacing: CGFloat = 14
    @ViewBuilder let content: () -> Content

    var body: some View {
        if horizontal {
            HStack(alignment: hAlignment, spacing: hSpacing) { content() }
        } else {
            VStack(alignment: vAlignment, spacing: vSpacing) { content() }
        }
    }
}

struct CompatShareMediaButton<Label: View>: View {
    let image: Image?
    let url: URL?
    let previewTitle: String
    @ViewBuilder let label: () -> Label

    init(image: Image, title: String, @ViewBuilder label: @escaping () -> Label) {
        self.image = image
        self.url = nil
        self.previewTitle = title
        self.label = label
    }

    init(url: URL, title: String, @ViewBuilder label: @escaping () -> Label) {
        self.image = nil
        self.url = url
        self.previewTitle = title
        self.label = label
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            if let image {
                ShareLink(item: image, preview: SharePreview(previewTitle, image: image)) {
                    label()
                }
            } else if let url {
                ShareLink(item: url, preview: SharePreview(previewTitle, image: Image(systemName: "video.fill"))) {
                    label()
                }
            }
        } else {
            if let url {
                CompatShareLink(item: url) { label() }
            } else {
                CompatShareLink(items: [previewTitle]) { label() }
            }
        }
    }
}

struct CompatGradientFill: View {
    let color: Color

    var body: some View {
        if #available(iOS 16.0, *) {
            Rectangle().fill(color.gradient)
        } else {
            Rectangle().fill(
                LinearGradient(colors: [color.opacity(0.82), color], startPoint: .top, endPoint: .bottom)
            )
        }
    }
}

extension Font {
    func compatWidthExpanded() -> Font {
        if #available(iOS 16.0, *) {
            return self.width(.expanded)
        }
        return self
    }
}

struct CompatBackupFileImporter: ViewModifier {
    @Binding var isPresented: Bool
    let allowedContentTypes: [UTType]
    let onResult: (Result<[URL], Error>) -> Void
    let onCancel: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.fileImporter(
                isPresented: $isPresented,
                allowedContentTypes: allowedContentTypes,
                allowsMultipleSelection: false,
                onCompletion: onResult,
                onCancellation: onCancel
            )
        } else {
            content.fileImporter(
                isPresented: $isPresented,
                allowedContentTypes: allowedContentTypes,
                allowsMultipleSelection: false,
                onCompletion: onResult
            )
        }
    }
}
