import SwiftUI

private let iconSize: CGFloat = 76
private let tileWidth: CGFloat = 118
private let columns = [GridItem(.adaptive(minimum: tileWidth, maximum: tileWidth + 10), spacing: 18)]

struct LauncherView: View {
    @ObservedObject var store: LauncherStore
    @FocusState private var searchFocused: Bool
    @State private var mainDropTargeted = false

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
                        .frame(maxWidth: 1240)
                        .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                // Бросили приложение из папки на пустое место — достаём из папки.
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
        .onChange(of: store.showToken) { searchFocused = true }
        .onAppear { searchFocused = true }
    }

    // MARK: - Шапка

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.7))
                TextField("Поиск", text: $store.search)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .foregroundStyle(.white)
                    .focused($searchFocused)
                    .onSubmit { store.launchFirstResult() }
                if !store.search.isEmpty {
                    Button { store.search = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(width: 300)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))

            Menu {
                Button("Разложить по категориям автоматически") { store.autoCategorize() }
                Button("Новая пустая папка") { store.newFolder(with: []) }
                Divider()
                Toggle("Прятать окно после запуска приложения", isOn: $store.hideAfterLaunch)
                Toggle("Прятать окно при переключении на другое приложение", isOn: $store.hideOnDeactivate)
                Divider()
                Toggle("Запускать при входе в систему", isOn: Binding(
                    get: { store.launchAtLogin },
                    set: { store.launchAtLogin = $0 }
                ))
                Button("Обновить список приложений") { store.reload() }
                Divider()
                Button("Удалить все папки") { store.resetAllFolders() }
                Divider()
                Button("Выйти из CategoryMac") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
    }

    // MARK: - Сетка

    @ViewBuilder
    private var grid: some View {
        if !store.search.isEmpty {
            let results = store.searchResults
            if results.isEmpty {
                Text("Ничего не найдено")
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 80)
            } else {
                LazyVGrid(columns: columns, spacing: 26) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, app in
                        AppTile(store: store, app: app, inFolder: false, highlighted: index == 0)
                    }
                }
            }
        } else {
            LazyVGrid(columns: columns, spacing: 26) {
                ForEach(store.sortedFolders) { folder in
                    FolderTile(store: store, folder: folder)
                }
                ForEach(store.unfiledApps) { app in
                    AppTile(store: store, app: app, inFolder: false)
                }
            }
        }
    }
}

// MARK: - Плитка приложения

struct AppTile: View {
    @ObservedObject var store: LauncherStore
    let app: AppItem
    let inFolder: Bool
    var highlighted = false
    @State private var hovering = false
    @State private var targeted = false

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: IconCache.shared.icon(for: app.url))
                .resizable()
                .interpolation(.high)
                .frame(width: iconSize, height: iconSize)
                .scaleEffect(targeted ? 1.12 : 1)
            Text(app.name)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 30, alignment: .top)
        }
        .frame(width: tileWidth)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(.white.opacity(targeted ? 0.25 : (hovering || highlighted) ? 0.12 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { store.launch(app) }
        .draggable(app.id) {
            Image(nsImage: IconCache.shared.icon(for: app.url))
                .resizable()
                .frame(width: iconSize, height: iconSize)
        }
        .dropDestination(for: String.self) { ids, _ in
            guard !inFolder, let dragged = ids.first, dragged != app.id else { return false }
            store.combine(dragged, onto: app.id)
            return true
        } isTargeted: { targeted = $0 && !inFolder }
        .animation(.easeOut(duration: 0.12), value: targeted)
        .contextMenu { menu }
        .help(app.name)
    }

    @ViewBuilder
    private var menu: some View {
        Button("Открыть") { store.launch(app) }
        Menu("Переместить в папку") {
            let current = store.folderID(of: app.id)
            ForEach(store.sortedFolders.filter { $0.id != current }) { folder in
                Button(folder.name) { store.move(app.id, to: folder.id) }
            }
            Divider()
            Button("Новая папка…") { store.newFolder(with: [app.id]) }
        }
        if store.folderID(of: app.id) != nil {
            Button("Убрать из папки") { store.removeFromFolder(app.id) }
        }
        Divider()
        Button("Показать в Finder") { store.revealInFinder(app) }
    }
}

// MARK: - Плитка папки

struct FolderTile: View {
    @ObservedObject var store: LauncherStore
    let folder: Folder
    @State private var hovering = false
    @State private var targeted = false

    var body: some View {
        let apps = store.apps(in: folder)
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(.white.opacity(targeted ? 0.4 : 0.2))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(18), spacing: 4), count: 3), spacing: 4) {
                    ForEach(apps.prefix(9)) { app in
                        Image(nsImage: IconCache.shared.icon(for: app.url))
                            .resizable()
                            .frame(width: 18, height: 18)
                    }
                }
                .padding(10)
            }
            .frame(width: iconSize, height: iconSize)
            .scaleEffect(targeted ? 1.12 : 1)

            Text(folder.name.isEmpty ? "Без названия" : folder.name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(height: 30, alignment: .top)
        }
        .frame(width: tileWidth)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(hovering ? 0.12 : 0)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { store.openFolderID = folder.id }
        .dropDestination(for: String.self) { ids, _ in
            ids.forEach { store.move($0, to: folder.id) }
            return true
        } isTargeted: { targeted = $0 }
        .animation(.easeOut(duration: 0.12), value: targeted)
        .contextMenu {
            Button("Открыть") { store.openFolderID = folder.id }
            Button("Переименовать") {
                store.freshFolderID = folder.id
                store.openFolderID = folder.id
            }
            Divider()
            Button("Удалить папку (приложения останутся)") { store.deleteFolder(folder.id) }
        }
    }
}

// MARK: - Открытая папка

struct FolderOverlay: View {
    @ObservedObject var store: LauncherStore
    let folder: Folder
    @FocusState private var titleFocused: Bool
    @State private var outsideTargeted = false

    var body: some View {
        ZStack {
            Color.black.opacity(outsideTargeted ? 0.45 : 0.35)
                .ignoresSafeArea()
                .onTapGesture { store.openFolderID = nil }
                // Вытащили приложение за пределы папки — убираем из неё.
                .dropDestination(for: String.self) { ids, _ in
                    ids.forEach(store.removeFromFolder)
                    return true
                } isTargeted: { outsideTargeted = $0 }

            VStack(spacing: 18) {
                TextField("Название папки", text: Binding(
                    get: { store.folder(id: folder.id)?.name ?? folder.name },
                    set: { store.rename(folder.id, to: $0) }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .focused($titleFocused)
                .onSubmit { titleFocused = false }

                let apps = store.apps(in: folder)
                if apps.isEmpty {
                    Text("Перетащите сюда приложения\nили используйте «Переместить в папку» в контекстном меню")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(40)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 22) {
                            ForEach(apps) { app in
                                AppTile(store: store, app: app, inFolder: true)
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxHeight: 520)
                }
            }
            .padding(28)
            .frame(maxWidth: 760)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                RoundedRectangle(cornerRadius: 26)
                    .fill(.regularMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 26).fill(Color.black.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.12)))
            )
            .contentShape(RoundedRectangle(cornerRadius: 26))
            .onTapGesture {} // клик по панели не закрывает папку
            .environment(\.colorScheme, .dark)
            .padding(60)
        }
        .onAppear {
            if store.freshFolderID == folder.id {
                titleFocused = true
                store.freshFolderID = nil
            }
        }
    }
}

// MARK: - Размытый фон

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .fullScreenUI
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
