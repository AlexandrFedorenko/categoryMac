import SwiftUI

/// Root view: search bar, grid of folders and apps, and the open-folder overlay.
struct LauncherView: View {
    @ObservedObject var store: LauncherStore
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        ZStack {
            VisualEffectBackground()
                .overlay(Color.black.opacity(0.28))
                .ignoresSafeArea()

            VStack(spacing: 22) {
                header
                ScrollView {
                    grid
                        .padding(.horizontal, 40)
                        .padding(.bottom, 60)
                        .frame(maxWidth: GridMetrics.maxContentWidth)
                        .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                // Dropping an app from a folder onto empty space takes it out of the folder.
                .dropDestination(for: String.self) { ids, _ in
                    ids.forEach(store.removeFromFolder)
                    return true
                }
            }
            .padding(.top, 14)

            if let folder = store.folder(id: store.openFolderID) {
                FolderOverlay(store: store, folder: folder)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.16), value: store.openFolderID)
        .onChange(of: store.presentationID) { isSearchFocused = true }
        .onAppear { isSearchFocused = true }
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
                .onSubmit(store.launchFirstSearchResult)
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
            Button("New Empty Folder") { store.createFolder() }
            Divider()
            Toggle("Hide Window After Opening an App", isOn: $store.hideAfterLaunch)
            Toggle("Hide Window When Switching to Another App", isOn: $store.hideOnDeactivate)
            Toggle("Launch at Login", isOn: Binding(
                get: { store.launchAtLogin },
                set: { store.launchAtLogin = $0 }
            ))
            Divider()
            Button("Refresh App List", action: store.reload)
            Button("Delete All Folders", role: .destructive, action: store.deleteAllFolders)
            Divider()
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
                ForEach(store.sortedFolders) { folder in
                    FolderTile(store: store, folder: folder)
                }
                ForEach(store.unfiledApps) { app in
                    AppTile(store: store, app: app, isInFolder: false)
                }
            }
        } else {
            let results = store.searchResults
            if results.isEmpty {
                Text("No Results")
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 80)
            } else {
                LazyVGrid(columns: GridMetrics.columns, spacing: GridMetrics.rowSpacing) {
                    ForEach(results) { app in
                        // The first result is what Return launches.
                        AppTile(store: store, app: app, isInFolder: false, isHighlighted: app.id == results.first?.id)
                    }
                }
            }
        }
    }
}
