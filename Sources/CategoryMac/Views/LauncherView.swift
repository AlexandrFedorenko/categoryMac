import SwiftUI

/// Root view: search bar, grid of folders and apps, and the open-folder overlay.
struct LauncherView: View {
    @ObservedObject var store: LauncherStore
    @FocusState private var isSearchFocused: Bool
    @State private var isBackgroundDropTarget = false

    var body: some View {
        ZStack {
            VisualEffectBackground()
                .overlay(Color.black.opacity(0.28))
                .ignoresSafeArea()

            VStack(spacing: 22) {
                header
                ScrollViewReader { proxy in
                    ScrollView {
                        grid
                            .padding(.horizontal, 40)
                            .padding(.bottom, 60)
                            .frame(maxWidth: GridMetrics.maxContentWidth)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollIndicators(.hidden)
                    // Dropping an app from a folder onto empty space takes it out of the folder.
                    .onDrop(
                        of: [.launcherItem],
                        delegate: BackgroundDropDelegate(store: store, isTargeted: $isBackgroundDropTarget)
                    )
                    .onChange(of: store.selection) { _, selection in
                        guard store.openFolderID == nil, let selection else { return }
                        withAnimation { proxy.scrollTo(selection) }
                    }
                }
            }
            .padding(.top, 14)

            if let folder = store.folder(id: store.openFolderID) {
                FolderOverlay(store: store, folder: folder)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: store.openFolderID)
        .alert(
            trashTitle,
            isPresented: Binding(
                get: { store.appPendingTrash != nil },
                set: { if !$0 { store.appPendingTrash = nil } }
            ),
            presenting: store.appPendingTrash
        ) { _ in
            Button("Move to Trash", role: .destructive) {
                Task { await store.confirmTrash() }
            }
            Button("Cancel", role: .cancel) { store.appPendingTrash = nil }
        } message: { _ in
            Text("You can put it back from the Trash in Finder.")
        }
        .alert(
            "Cannot Move to Trash",
            isPresented: Binding(
                get: { store.trashError != nil },
                set: { if !$0 { store.trashError = nil } }
            )
        ) {
            Button("OK", role: .cancel) { store.trashError = nil }
        } message: {
            Text(store.trashError ?? "")
        }
        .onChange(of: store.presentationID) { isSearchFocused = true }
        .onAppear { isSearchFocused = true }
    }

    private var trashTitle: String {
        String(localized: "Move “\(store.appPendingTrash?.name ?? "")” to the Trash?")
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            searchField
            optionsMenu
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityHidden(true)
            TextField("Search", text: $store.search)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .foregroundStyle(.white)
                .focused($isSearchFocused)
            if !store.search.isEmpty {
                Button { store.search = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 300)
        .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
    }

    private var optionsMenu: some View {
        Menu {
            Button("Sort into Categories Automatically", action: store.autoCategorize)
            Button("Sort Alphabetically", action: store.sortAlphabetically)
            Button("New Empty Folder") { store.createFolder() }
            Button("Refresh App List", action: store.reload)
            Divider()
            Button("Settings…") { NSApp.sendAction(#selector(AppDelegate.showSettings(_:)), to: nil, from: nil) }
            Button("Quit CategoryMac") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 18))
                .foregroundStyle(.white.opacity(0.8))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Settings")
    }

    // MARK: - Grid

    @ViewBuilder
    private var grid: some View {
        if store.search.isEmpty {
            LazyVGrid(columns: GridMetrics.columns, spacing: GridMetrics.rowSpacing) {
                ForEach(store.topLevelEntries) { entry in
                    switch entry {
                    case .folder(let folder):
                        FolderTile(store: store, folder: folder).id(entry.id)
                    case .app(let app):
                        AppTile(store: store, app: app, dropContext: .topLevel).id(entry.id)
                    }
                }
            }
            .reportColumnCount { store.gridColumns = $0 }
        } else {
            let results = store.searchResults
            if results.isEmpty {
                Text("No Results")
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 80)
            } else {
                LazyVGrid(columns: GridMetrics.columns, spacing: GridMetrics.rowSpacing) {
                    ForEach(results) { app in
                        AppTile(store: store, app: app, dropContext: nil).id(GridItemID.app(app.id))
                    }
                }
                .reportColumnCount { store.gridColumns = $0 }
            }
        }
    }
}
