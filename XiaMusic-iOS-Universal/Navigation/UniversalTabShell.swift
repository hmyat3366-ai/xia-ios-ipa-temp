import SwiftUI
import BitChordShared
#if os(iOS)
import UIKit
#endif

/// Universal iPhone & iPad navigation shell supporting iOS 15.0 through iOS 26+.
/// - On iOS 18+, delegates to BitChord's `.tabViewStyle(.sidebarAdaptable)` shell.
/// - On iOS 15–17 (including iPhone 7 on iOS 15.8.x and iPadOS 15–17), renders:
///   - iPhone (compact): 5-tab `TabView` with Liquid Glass `PlaybackPill` above the bar.
///   - iPad (regular): Adaptive two-column split sidebar (navigation + Library sections +
///     user playlists + account/Settings footer) beside a detail stack with centered `PlaybackPill`.
struct LegacyUniversalShell: View {
    @Binding var selection: Int
    @ObservedObject var homeFeed: FeedLoader
    var sidebarPlaylists: [UserPlaylistDTO]
    var sidebarArtwork: [String: UIImage]
    var onOpenPlaylist: (UserPlaylistDTO) -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    @EnvironmentObject private var appModel: AppModel
    @EnvironmentObject private var auth: AuthController
    @StateObject private var padNavigator = PathNavigator()

    private var activeTab: AppModel.Tab {
        AppModel.Tab(rawValue: selection) ?? .home
    }

    var body: some View {
        if sizeClass == .regular {
            iPadLegacySplitShell
        } else {
            iPhoneLegacyTabShell
        }
    }

    // MARK: - iPhone (iOS 15–17)

    private var iPhoneLegacyTabShell: some View {
        TabView(selection: Binding(
            get: {
                let tab = AppModel.Tab(rawValue: selection) ?? .home
                if tab == .radio || tab == .libraryMadeForYou { return AppModel.Tab.radio.rawValue }
                if tab.rawValue >= AppModel.Tab.libraryYouTube.rawValue && tab != .radio {
                    return AppModel.Tab.library.rawValue
                }
                return tab.rawValue
            },
            set: { newValue in
                let tab = AppModel.Tab(rawValue: newValue) ?? .home
                if tab == .search && tab == activeTab {
                    appModel.searchFocusTrigger &+= 1
                }
                if tab == .search {
                    appModel.focusSearch = true
                }
                selection = newValue
            }
        )) {
            CompatNavigationStack { HomeView(feed: homeFeed) }
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(AppModel.Tab.home.rawValue)

            CompatNavigationStack { ExploreView() }
                .tabItem { Label("Explore", systemImage: "square.grid.2x2.fill") }
                .tag(AppModel.Tab.explore.rawValue)

            CompatNavigationStack { RadioView() }
                .tabItem { Label("Radio", systemImage: "dot.radiowaves.left.and.right") }
                .tag(AppModel.Tab.radio.rawValue)

            CompatNavigationStack { LibraryView() }
                .tabItem { Label("Library", systemImage: "square.stack.fill") }
                .tag(AppModel.Tab.library.rawValue)

            CompatNavigationStack { SearchView() }
                .tabItem { Label("Search", systemImage: "magnifyingglass") }
                .tag(AppModel.Tab.search.rawValue)
        }
        .safeAreaInset(edge: .bottom) {
            PlaybackPill()
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
        }
    }

    // MARK: - iPad (iPadOS 15–17)

    private var iPadLegacySplitShell: some View {
        CompatNavigationSplitView {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        sidebarRow(.home, title: "Home", symbol: "house.fill")
                        sidebarRow(.explore, title: "Explore", symbol: "square.grid.2x2.fill")
                        sidebarRow(.radio, title: "Radio", symbol: "dot.radiowaves.left.and.right")
                        sidebarRow(.search, title: "Search", symbol: "magnifyingglass")

                        sidebarHeader("Library")
                        sidebarRow(.libraryYouTube, title: "Recently Played", symbol: "clock")
                        sidebarRow(.libraryArtists, title: "Artists", symbol: "music.mic")
                        sidebarRow(.libraryAlbums, title: "Albums", symbol: "square.stack")
                        sidebarRow(.librarySongs, title: "Songs", symbol: "music.note")
                        sidebarRow(.librarySubscriptions, title: "Subscriptions", symbol: "bell")
                        sidebarRow(.libraryMadeForYou, title: "Made for You", symbol: "person.crop.square")
                        sidebarRow(.libraryDownloads, title: "Downloads", symbol: "arrow.down.circle")
                        sidebarRow(.libraryOnDevice, title: "On Device", symbol: "music.note.house")
                        sidebarRow(.libraryPlaylists, title: "Playlists", symbol: "music.note.list")
                        if WebDavStore.shared.isConfigured {
                            sidebarRow(.libraryWebDav, title: "WebDAV", symbol: "cloud")
                        }

                        if auth.signedIn || !sidebarPlaylists.isEmpty {
                            sidebarHeader("Playlists")
                            ForEach(sidebarPlaylists) { playlist in
                                Button {
                                    onOpenPlaylist(playlist)
                                } label: {
                                    HStack(spacing: 10) {
                                        if let img = sidebarArtwork[playlist.playlistId] {
                                            Image(uiImage: img)
                                                .resizable()
                                                .frame(width: 22, height: 22)
                                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        } else {
                                            Image(systemName: "music.note.list")
                                                .frame(width: 22, height: 22)
                                        }
                                        Text(playlist.title)
                                            .lineLimit(1)
                                            .foregroundColor(.primary)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }

                Divider()
                IPadSidebarFooter()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
            }
            .navigationTitle("Xia Music")
        } detail: {
            CompatNavigationStack {
                legacyPadDetail
            }
            .safeAreaInset(edge: .bottom) {
                PlaybackPill()
                    .frame(maxWidth: 620)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private var legacyPadDetail: some View {
        switch activeTab {
        case .home: HomeView(feed: homeFeed)
        case .explore: ExploreView()
        case .radio: RadioView()
        case .search: SearchView()
        case .library: LibraryView()
        case .libraryPlaylists: LibraryView(lockedSection: .playlists)
        case .librarySongs: LibraryView(lockedSection: .songs)
        case .libraryAlbums: LibraryView(lockedSection: .albums)
        case .libraryArtists: LibraryView(lockedSection: .artists)
        case .librarySubscriptions: LibraryView(lockedSection: .subscriptions)
        case .libraryMadeForYou: LibraryView(lockedSection: .madeForYou)
        case .libraryDownloads: LibraryView(lockedSection: .downloads)
        case .libraryOnDevice: LibraryView(lockedSection: .ondevice)
        case .libraryWebDav: LibraryView(lockedSection: .webdav)
        default: LibraryView(lockedSection: .youtube)
        }
    }

    private func sidebarHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundColor(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 4)
    }

    private func sidebarRow(_ tab: AppModel.Tab, title: LocalizedStringKey, symbol: String) -> some View {
        let isSelected = activeTab == tab
        return Button {
            if tab == .search { appModel.focusSearch = true }
            selection = tab.rawValue
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .foregroundColor(isSelected ? .accentColor : .primary.opacity(0.85))
                    .frame(width: 22, height: 22)
                Text(title)
                    .compatFontWeight(isSelected ? .semibold : .regular)
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - iOS 18+ Adaptable Tab & Sidebar Shell

@available(iOS 18.0, *)
struct ModernAdaptableTabShell: View {
    @Binding var selection: Int
    var tabBinding: Binding<RootView.RootPage>
    @ObservedObject var homeFeed: FeedLoader
    @ObservedObject var pageHistories: PageHistories
    @ObservedObject var sidebarGuard: SidebarSelectionGuard
    var sidebarPlaylists: [UserPlaylistDTO]
    var sidebarArtwork: [String: UIImage]
    var openSidebarPlaylist: (String) -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.colorScheme) private var sidebarScheme
    @State private var tabCustomization = TabViewCustomization()

    private static let librarySections: [(tab: AppModel.Tab, title: LocalizedStringKey, symbol: String)] = [
        (.libraryYouTube, "Recently Played", "clock"),
        (.libraryArtists, "Artists", "music.mic"),
        (.libraryAlbums, "Albums", "square.stack"),
        (.librarySongs, "Songs", "music.note"),
        (.librarySubscriptions, "Subscriptions", "bell"),
        (.libraryMadeForYou, "Made for You", "person.crop.square"),
        (.libraryDownloads, "Downloads", "arrow.down.circle"),
        (.libraryOnDevice, "On Device", "music.note.house"),
        (.libraryPlaylists, "Playlists", "music.note.list"),
    ]

    private func resolvedTab(_ tab: AppModel.Tab) -> AppModel.Tab {
        if sizeClass == .regular {
            return tab == .sidebarPlaylist ? .libraryPlaylists : tab
        }
        if tab == .radio || tab == .libraryMadeForYou { return .radio }
        return (tab != .radio && tab.rawValue >= AppModel.Tab.libraryYouTube.rawValue) ? .library : tab
    }

    private func sidebarLabel(_ title: LocalizedStringKey, symbol: String, tab: AppModel.Tab) -> some View {
        let icons = SidebarSymbols.pair(symbol, dark: sidebarScheme == .dark)
        let active = resolvedTab(AppModel.Tab(rawValue: selection) ?? .home) == tab
        return Label { Text(title) } icon: {
            Image(uiImage: active ? icons.active : icons.idle).renderingMode(.original)
        }
    }

    @ViewBuilder
    private func librarySection(_ section: AppModel.Tab) -> some View {
        Group {
            switch section {
            case .libraryPlaylists: LibraryView(lockedSection: .playlists)
            case .librarySongs: LibraryView(lockedSection: .songs)
            case .libraryAlbums: LibraryView(lockedSection: .albums)
            case .libraryArtists: LibraryView(lockedSection: .artists)
            case .librarySubscriptions: LibraryView(lockedSection: .subscriptions)
            case .libraryMadeForYou: LibraryView(lockedSection: .madeForYou)
            case .libraryDownloads: LibraryView(lockedSection: .downloads)
            case .libraryOnDevice: LibraryView(lockedSection: .ondevice)
            case .libraryWebDav: LibraryView(lockedSection: .webdav)
            default: LibraryView(lockedSection: .youtube)
            }
        }
        .historyStack(pageHistories.navigator(RootView.RootPage.tab(section)))
        .modifier(iPadPlaybackChrome())
    }

    var body: some View {
        TabView(selection: tabBinding) {
            if sizeClass == .regular {
                Tab(value: RootView.RootPage.tab(.home)) {
                    HomeView(feed: homeFeed)
                        .historyStack(pageHistories.navigator(RootView.RootPage.tab(.home)))
                        .modifier(iPadPlaybackChrome())
                } label: {
                    sidebarLabel("Home", symbol: "house.fill", tab: .home)
                }
                Tab(value: RootView.RootPage.tab(.explore)) {
                    ExploreView()
                        .historyStack(pageHistories.navigator(RootView.RootPage.tab(.explore)))
                        .modifier(iPadPlaybackChrome())
                } label: {
                    sidebarLabel("Explore", symbol: "square.grid.2x2.fill", tab: .explore)
                }
                Tab(value: RootView.RootPage.tab(.radio)) {
                    RadioView()
                        .historyStack(pageHistories.navigator(RootView.RootPage.tab(.radio)))
                        .modifier(iPadPlaybackChrome())
                } label: {
                    sidebarLabel("Radio", symbol: "dot.radiowaves.left.and.right", tab: .radio)
                }
                TabSection("Library") {
                    Tab(value: RootView.RootPage.tab(.library)) {
                        LibraryView()
                            .environment(\.openLibraryShelf, { tab in
                                pageHistories.navigator(RootView.RootPage.tab(tab)).path = []
                                selection = tab.rawValue
                            })
                            .historyStack(pageHistories.navigator(RootView.RootPage.tab(.library)))
                            .modifier(iPadPlaybackChrome())
                    } label: { Text("Library") }
                    .customizationID("xiamusic.library.overview")
                    .defaultVisibility(.hidden, for: .sidebar)
                    .customizationBehavior(.disabled, for: .sidebar)
                    .tabPlacement(.sidebarOnly)

                    ForEach(Self.librarySections, id: \.tab) { section in
                        Tab(value: RootView.RootPage.tab(section.tab)) {
                            librarySection(section.tab)
                        } label: {
                            sidebarLabel(section.title, symbol: section.symbol, tab: section.tab)
                        }
                    }
                    if WebDavStore.shared.isConfigured {
                        Tab(value: RootView.RootPage.tab(.libraryWebDav)) {
                            librarySection(.libraryWebDav)
                        } label: {
                            sidebarLabel("WebDAV", symbol: "cloud", tab: .libraryWebDav)
                        }
                    }
                }
                Tab(value: RootView.RootPage.tab(.search), role: .search) {
                    SearchView()
                        .historyStack(pageHistories.navigator(RootView.RootPage.tab(.search)))
                        .modifier(iPadPlaybackChrome())
                } label: {
                    sidebarLabel("Search", symbol: "magnifyingglass", tab: .search)
                }
                TabSection("Playlists") {
                    ForEach(sidebarPlaylists) { playlist in
                        Tab(value: RootView.RootPage.playlist(playlist.playlistId)) {
                            Color.clear
                        } label: {
                            Label {
                                Text(playlist.title)
                            } icon: {
                                if let art = sidebarArtwork[playlist.playlistId] {
                                    Image(uiImage: art).renderingMode(.original)
                                } else {
                                    Image(systemName: "music.note.list")
                                }
                            }
                        }
                        .customizationID("xiamusic.sidebar.playlist.\(playlist.playlistId)")
                        .tabPlacement(.sidebarOnly)
                    }
                }
                .customizationID("xiamusic.sidebar.playlists")
                .defaultVisibility(.hidden, for: .tabBar)
            } else {
                Tab("Home", systemImage: "house.fill", value: RootView.RootPage.tab(.home)) {
                    HomeView(feed: homeFeed)
                }
                Tab("Explore", systemImage: "square.grid.2x2.fill", value: RootView.RootPage.tab(.explore)) {
                    ExploreView()
                }
                Tab("Radio", systemImage: "dot.radiowaves.left.and.right", value: RootView.RootPage.tab(.radio)) {
                    RadioView()
                }
                Tab("Library", systemImage: "square.stack.fill", value: RootView.RootPage.tab(.library)) {
                    LibraryView()
                }
                Tab("Search", systemImage: "magnifyingglass", value: RootView.RootPage.tab(.search), role: .search) {
                    SearchView()
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .tabViewCustomization($tabCustomization)
        .environment(\.sidebarGuard, sidebarGuard)
        .onAppear {
            sidebarGuard.onLibrary = { [pageHistories, destination = $selection] in
                pageHistories.navigator(RootView.RootPage.tab(.library)).path = []
                destination.wrappedValue = AppModel.Tab.library.rawValue
            }
            sidebarGuard.onPlaylist = { index in
                if sidebarPlaylists.indices.contains(index) { openSidebarPlaylist(sidebarPlaylists[index].playlistId) }
            }
        }
        .onDisappear {
            sidebarGuard.onPlaylist = { _ in }
        }
        .tabViewSidebarBottomBar { IPadSidebarFooter() }
        .modifier(PlaybackPillMount())
    }
}
