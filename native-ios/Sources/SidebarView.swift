import SwiftUI

struct SessionsSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var showProjects = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showProjects = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "folder")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(Theme.accentLight)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.project?.displayName ?? "Проект")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                Text(model.project?.canonical ?? "")
                                    .font(.caption2)
                                    .foregroundColor(Theme.muted)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Theme.muted)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface2)
                }

                Section {
                    if model.sessions.isEmpty {
                        Text("Сессий пока нет. Начните новый чат.")
                            .font(.subheadline)
                            .foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 18)
                            .listRowBackground(Color.clear)
                    } else {
                        ForEach(model.sessions) { s in
                            Button {
                                Task {
                                    await model.openSession(s.id)
                                    dismiss()
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(s.title ?? "Новая сессия")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(Theme.text)
                                            .lineLimit(1)
                                        HStack(spacing: 5) {
                                            if model.activeIDs.contains(s.id) {
                                                Circle().fill(Theme.cyan).frame(width: 6, height: 6)
                                            }
                                            Text(relativeTime(s.time?.updated ?? s.time?.created))
                                                .font(.system(size: 11.5))
                                                .foregroundColor(Theme.muted)
                                        }
                                    }
                                    Spacer()
                                    if model.sessionId == s.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(Theme.accentLight)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(Theme.surface)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    Task { await model.deleteSession(s.id) }
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Сессии")
                        Spacer()
                        Button("+ Новая") {
                            model.newChat()
                            dismiss()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Theme.accentLight)
                        .textCase(nil)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("OpenCode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Закрыть") { dismiss() }.foregroundColor(Theme.accentLight)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { model.newChat(); dismiss() } label: {
                        Image(systemName: "square.and.pencil").font(.system(size: 16, weight: .semibold))
                    }
                }
            }
            .refreshable { await model.loadSessions() }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.online ? Theme.green : Theme.pink)
                        .frame(width: 7, height: 7)
                    Text(model.conn?.url ?? "")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("Настройки") { showSettings = true }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Theme.accentLight)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .overlay(Divider(), alignment: .top)
            }
            .sheet(isPresented: $showProjects) { ProjectPickerSheet() }
            .sheet(isPresented: $showSettings) { SettingsSheet() }
        }
        .preferredColorScheme(.dark)
    }
}

struct ProjectPickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.projects) { p in
                    Button {
                        Task {
                            await model.selectProject(p)
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 10) {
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
                            if model.project?.id == p.id {
                                Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.accentLight)
                            }
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Theme.surface)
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
        }
        .preferredColorScheme(.dark)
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
            .background(Theme.bg.ignoresSafeArea())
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
