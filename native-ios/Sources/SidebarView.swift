import SwiftUI

struct SessionsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showProjects = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        serverCard
                        projectCard
                        HStack(alignment: .center) {
                            Text("СЕССИИ")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(0.8)
                                .foregroundColor(Theme.faint)
                            Spacer()
                            Button {
                                model.newChat()
                                dismiss()
                            } label: {
                                Label("Новая", systemImage: "plus")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(Theme.accentLight)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 4)

                        if model.sessions.isEmpty {
                            emptySessions
                        } else {
                            VStack(spacing: 8) {
                                ForEach(model.sessions) { s in
                                    sessionRow(s)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                }
                .refreshable { await model.loadSessions() }
            }
            .navigationTitle("OpenCode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(Theme.accentLight)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill").font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text)
                    }
                }
            }
            .sheet(isPresented: $showProjects) { ProjectPickerSheet() }
            .sheet(isPresented: $showSettings) { SettingsSheet() }
        }
        .preferredColorScheme(.dark)
    }

    private var serverCard: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle().fill((model.online ? Theme.green : Theme.pink).opacity(0.18)).frame(width: 38, height: 38)
                Circle().fill(model.online ? Theme.green : Theme.pink).frame(width: 9, height: 9)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.online ? "Сервер на связи" : "Нет соединения")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text((model.conn?.url ?? "") + (model.serverInfo?.version.map { " · v\($0)" } ?? ""))
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.accentLight)
                    .frame(width: 34, height: 34)
                    .background(Theme.accent.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Theme.surface.opacity(0.92))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var projectCard: some View {
        Button { showProjects = true } label: {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.16))
                        .frame(width: 36, height: 36)
                    Image(systemName: "folder.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.accentLight)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("РАБОЧАЯ ПАПКА")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.7)
                        .foregroundColor(Theme.faint)
                    Text(model.project?.displayName ?? "Проект")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    Text(model.project?.canonical ?? "")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
            }
            .padding(12)
            .background(Theme.surface.opacity(0.92))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var emptySessions: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(Theme.accentLight.opacity(0.85))
            Text("Сессий пока нет")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.text)
            Text("Начните новый чат - он появится здесь.")
                .font(.footnote)
                .foregroundColor(Theme.muted)
            Button {
                model.newChat()
                dismiss()
            } label: {
                Text("Новый чат")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(Theme.accentGradient)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
        .background(Theme.surface.opacity(0.7))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func sessionRow(_ s: SessionItem) -> some View {
        let active = model.sessionId == s.id
        let running = model.activeIDs.contains(s.id)
        return HStack(spacing: 8) {
            Button {
                Task {
                    await model.openSession(s.id)
                    dismiss()
                }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(active ? Theme.accent.opacity(0.26) : Theme.surface2)
                            .frame(width: 32, height: 32)
                        Image(systemName: running ? "waveform" : "bubble.left.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(active ? Theme.accentLight : Theme.muted)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.title ?? "Новая сессия")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            if running { Circle().fill(Theme.cyan).frame(width: 6, height: 6) }
                            Text(relativeTime(s.time?.updated ?? s.time?.created))
                                .font(.system(size: 11.5))
                                .foregroundColor(Theme.muted)
                            if let provider = s.model?.providerID, provider == "opencode-go" {
                                Text("подписка")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(Theme.accentLight)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Theme.accent.opacity(0.2))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    Task {
                        await model.openSession(s.id)
                        dismiss()
                    }
                } label: { Label("Открыть", systemImage: "arrow.up.right.square") }
                Button(role: .destructive) {
                    Task { await model.deleteSession(s.id) }
                } label: { Label("Удалить", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.faint)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(active ? Color(red: 0.125, green: 0.1, blue: 0.21) : Theme.surface.opacity(0.92))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(active ? Theme.accent.opacity(0.5) : Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

struct ProjectPickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showBrowser = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.projects) { p in
                        Button {
                            Task {
                                await model.selectProject(p)
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 15))
                                    .foregroundColor(Theme.accentLight.opacity(0.9))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.displayName)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(Theme.text)
                                    Text(p.canonical)
                                        .font(.caption2)
                                        .foregroundColor(Theme.muted)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                if model.project?.id == p.id || normPath(model.project?.canonical ?? "") == normPath(p.canonical) {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.accentLight)
                                }
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.surface)
                    }
                    Button {
                        showBrowser = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Другая папка…")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                Text("Выбрать папку на сервере или создать новую")
                                    .font(.caption2)
                                    .foregroundColor(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Theme.muted)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface2)
                } header: {
                    Text("Рабочая папка")
                } footer: {
                    Text("Агент работает с файлами внутри выбранной папки. Новые папки создаются прямо на сервере.")
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Проект")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }.foregroundColor(Theme.accentLight)
                }
            }
            .sheet(isPresented: $showBrowser) {
                FolderBrowserSheet(start: model.project?.canonical ?? model.defaultDirectory ?? "/") {
                    showBrowser = false
                    dismiss()
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct FolderBrowserSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let onDone: () -> Void

    @State private var currentDir: String
    @State private var folders: [FSEntry] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var showNewFolder = false
    @State private var newName = ""
    @State private var creating = false

    init(start: String, onDone: @escaping () -> Void) {
        let s = start.isEmpty ? "/" : start
        _currentDir = State(initialValue: s)
        self.onDone = onDone
    }

    private var parent: String { parentDirectory(currentDir) }
    private var canGoUp: Bool { parent != currentDir }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button { load(parent) } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(Theme.text)
                            .frame(width: 36, height: 36)
                            .background(Theme.surface2)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canGoUp)
                    .opacity(canGoUp ? 1 : 0.35)

                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill").foregroundColor(Theme.accentLight)
                        Text(currentDir)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 8)

                Divider().overlay(Theme.border)

                if loading {
                    Spacer()
                    ProgressView().tint(Theme.accentLight)
                    Spacer()
                } else if let err = errorText {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.title2).foregroundColor(Theme.pink)
                        Text(err).font(.footnote).foregroundColor(Color(red: 1, green: 0.76, blue: 0.8)).multilineTextAlignment(.center)
                        Button("Повторить") { load(currentDir) }
                            .font(.footnote.weight(.semibold)).foregroundColor(Theme.accentLight)
                        Button("На уровень выше") { load(parent) }
                            .font(.footnote.weight(.semibold)).foregroundColor(Theme.muted)
                            .opacity(canGoUp ? 1 : 0)
                    }
                    .padding(24)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if folders.isEmpty {
                                Text("Подпапок нет. Можно выбрать эту папку или создать новую.")
                                    .font(.footnote)
                                    .foregroundColor(Theme.muted)
                                    .multilineTextAlignment(.center)
                                    .padding(.vertical, 30)
                                    .padding(.horizontal, 18)
                            }
                            ForEach(folders) { f in
                                Button { load(joinPath(currentDir, f.name)) } label: {
                                    HStack(spacing: 11) {
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 17))
                                            .foregroundColor(Theme.accentLight.opacity(0.9))
                                        Text(f.name)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(Theme.text)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(Theme.faint)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                Divider().overlay(Theme.border).padding(.leading, 44)
                            }
                            Button {
                                newName = ""
                                showNewFolder = true
                            } label: {
                                HStack(spacing: 11) {
                                    Image(systemName: "folder.badge.plus")
                                        .font(.system(size: 17))
                                        .foregroundColor(Theme.cyan)
                                    Text("Новая папка…")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(Theme.cyan)
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 14)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
            }
            .background(AppBackground())
            .navigationTitle("Выбор папки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }.foregroundColor(Theme.accentLight)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        newName = ""
                        showNewFolder = true
                    } label: {
                        Image(systemName: "folder.badge.plus").font(.system(size: 16, weight: .semibold))
                    }
                    .disabled(loading || creating)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Готово") { hideKeyboard() }
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Task {
                        let dir = currentDir
                        await model.selectDirectory(dir)
                        onDone()
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Выбрать эту папку").font(.system(size: 16, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Theme.accentGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: Color(red: 0.43, green: 0.16, blue: 0.85).opacity(0.3), radius: 12, y: 5)
                }
                .buttonStyle(.plain)
                .disabled(loading || creating)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .background(Theme.bg.opacity(0.96))
            }
            .alert("Новая папка", isPresented: $showNewFolder) {
                TextField("Имя папки", text: $newName)
                Button("Создать") {
                    Task { await createFolder() }
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Папка будет создана в \(currentDir)")
            }
        }
        .preferredColorScheme(.dark)
        .simultaneousGesture(TapGesture().onEnded { hideKeyboard() })
        .onAppear {
            if loading { load(currentDir) }
        }
    }

    private func load(_ dir: String) {
        loading = true
        errorText = nil
        Task { @MainActor in
            do {
                let items = try await model.listFolders(dir)
                folders = items
                currentDir = dir
                loading = false
            } catch {
                errorText = friendlyError(error)
                loading = false
            }
        }
    }

    private func createFolder() async {
        let name = newName
        creating = true
        do {
            let target = try await model.createFolder(in: currentDir, name: name)
            model.showToast("Папка создана: \(target)")
            load(currentDir)
        } catch {
            model.showToast(friendlyError(error))
        }
        creating = false
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    infoCard
                    VStack(spacing: 10) {
                        Button {
                            Task { await model.checkConnection() }
                        } label: {
                            Label("Проверить связь", systemImage: "arrow.clockwise")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Theme.text)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Theme.surface2)
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)

                        Button {
                            confirmLogout = true
                        } label: {
                            Text("Отключиться от сервера")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Color(red: 1, green: 0.7, blue: 0.75))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Theme.pink.opacity(0.1))
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.pink.opacity(0.25), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)
                    }
                    Text("Пароль сервера хранится в Keychain устройства. Подключение своих провайдеров и подписок доступно в веб-версии или через OAuth на сервере.")
                        .font(.caption)
                        .foregroundColor(Theme.faint)
                        .lineSpacing(2)
                }
                .padding(16)
            }
            .background(AppBackground())
            .navigationTitle("Сервер и настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }.foregroundColor(Theme.accentLight)
                }
            }
            .confirmationDialog("Отключиться от сервера?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Отключиться", role: .destructive) {
                    dismiss()
                    model.disconnect()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Адрес и пароль будут удалены с устройства.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            infoRow("СЕРВЕР", model.conn?.url ?? "—")
            infoRow("ВЕРСИЯ OPENCODE", model.serverInfo?.version ?? "—")
            infoRow("ХОСТ", model.serverInfo?.hostname ?? "—")
            infoRow("ПРОЕКТ", model.project?.canonical ?? "—")
            infoRow("МОДЕЛЬ ПО УМОЛЧАНИЮ", model.modelName(model.defaultModel))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(key)
                .font(.system(size: 10.5, weight: .bold))
                .tracking(0.6)
                .foregroundColor(Theme.faint)
            Text(value)
                .font(.system(size: 14))
                .foregroundColor(Color(red: 0.85, green: 0.83, blue: 0.94))
                .textSelection(.enabled)
        }
    }
}
