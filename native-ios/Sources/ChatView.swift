import SwiftUI
import UIKit

struct ChatView: View {
    @EnvironmentObject var model: AppModel
    @State private var draft = ""
    @State private var showSessions = false
    @State private var showModelPicker = false
    @State private var showSettings = false
    @FocusState private var inputFocused: Bool

    private var title: String {
        if model.sessionId != nil { return model.session?.title ?? "Новая сессия" }
        return "Новый чат"
    }

    private var subtitle: String {
        if !model.online { return "нет соединения" }
        if model.busy { return "работает…" }
        return model.project?.displayName ?? "онлайн"
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.sending
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                if !model.online {
                    Button {
                        Task {
                            await model.checkHealth()
                            if model.online { await model.loadSessions() }
                        }
                    } label: {
                        HStack(spacing: 9) {
                            ProgressView().scaleEffect(0.55).frame(width: 14, height: 14)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Нет соединения с сервером").font(.footnote.weight(.semibold))
                                Text("Проверяем связь и переподключаемся…").font(.caption2).opacity(0.85)
                            }
                            Spacer()
                            Text("Повторить").font(.caption.weight(.bold)).padding(.horizontal, 10).padding(.vertical, 6).background(Color.white.opacity(0.1)).clipShape(Capsule())
                        }
                        .foregroundColor(Color(red: 1, green: 0.86, blue: 0.89))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Theme.pink.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.pink.opacity(0.28), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                    }
                    .buttonStyle(.plain)
                }
                messagesList
                composer
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { showSessions = true } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.text)
                        .frame(width: 36, height: 36)
                        .background(Theme.surface2.opacity(0.9))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }
            ToolbarItem(placement: .principal) {
                VStack(spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(!model.online ? Theme.pink : (model.busy ? Theme.accentLight : Theme.green))
                            .frame(width: 6, height: 6)
                        Text(subtitle)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(!model.online ? Theme.pink : (model.busy ? Theme.accentLight : Theme.muted))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 210)
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Menu {
                    Button { showSettings = true } label: { Label("Сервер и настройки", systemImage: "gearshape") }
                    Button { showModelPicker = true } label: { Label("Выбрать модель", systemImage: "cpu") }
                    Button { Task { await model.loadSessions() } } label: { Label("Обновить сессии", systemImage: "arrow.clockwise") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.text)
                        .frame(width: 36, height: 36)
                        .background(Theme.surface2.opacity(0.9))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                Button { model.newChat() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(Theme.accentGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .shadow(color: Theme.accent.opacity(0.4), radius: 8, y: 3)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { hideKeyboard() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.accentLight)
            }
        }
        .toolbarBackground(Theme.bg.opacity(0.97), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .simultaneousGesture(TapGesture().onEnded { hideKeyboard() })
        .sheet(isPresented: $showSessions) { SessionsSheet() }
        .sheet(isPresented: $showModelPicker) { ModelPickerSheet() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .sheet(item: $model.activePermission) { perm in PermissionSheet(perm: perm) }
    }

    private var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if model.loadingMessages {
                        loadingView
                    } else if model.messages.isEmpty {
                        EmptyChatView { suggestion in draft = suggestion }
                            .padding(.top, 34)
                    } else {
                        ForEach(model.messages) { msg in
                            MessageRow(msg: msg).id(msg.id)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 12)
                .padding(.top, 12)
                .padding(.bottom, 6)
            }
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: model.messages.count) { _ in scrollToBottom(proxy) }
            .onChange(of: model.streamTick) { _ in scrollToBottom(proxy) }
            .onChange(of: model.sessionId) { _ in
                DispatchQueue.main.async { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.12)) {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView().tint(Theme.accentLight)
            Text("Загружаем сообщения…").font(.footnote).foregroundColor(Theme.muted)
        }
        .padding(.top, 120)
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if model.activePermission == nil, let p = model.pendingPermissions.first {
                Button { model.activePermission = p } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text("Запрос разрешения" + (model.pendingPermissions.count > 1 ? " (\(model.pendingPermissions.count))" : ""))
                        Spacer()
                    }
                    .font(.footnote.weight(.bold))
                    .foregroundColor(Color(red: 0.11, green: 0.075, blue: 0.01))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(LinearGradient(colors: [Theme.amber, Color(red: 0.85, green: 0.47, blue: 0.02)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 6) {
                HStack(alignment: .bottom, spacing: 4) {
                    TextField("Напишите агенту…", text: $draft, axis: .vertical)
                        .lineLimit(1...5)
                        .font(.system(size: 16))
                        .foregroundColor(Theme.text)
                        .tint(Theme.accentLight)
                        .focused($inputFocused)
                        .padding(.leading, 14)
                        .padding(.vertical, 11)
                    if model.busy {
                        Button { model.interrupt() } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(red: 1, green: 0.78, blue: 0.82))
                                .frame(width: 40, height: 40)
                                .background(Theme.pink.opacity(0.16))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Theme.pink.opacity(0.32), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: sendDraft) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .heavy))
                            .foregroundColor(.white)
                            .frame(width: 42, height: 42)
                            .background(Theme.accentGradient)
                            .clipShape(Circle())
                            .shadow(color: Theme.accent.opacity(canSend ? 0.5 : 0), radius: 10, y: 4)
                            .opacity(canSend ? 1 : 0.32)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .padding(.trailing, 4)
                    .padding(.bottom, 3)
                }
                .background(
                    RoundedRectangle(cornerRadius: 25, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.12, green: 0.105, blue: 0.185), Color(red: 0.086, green: 0.075, blue: 0.137)], startPoint: .top, endPoint: .bottom))
                        .overlay(
                            RoundedRectangle(cornerRadius: 25, style: .continuous)
                                .stroke(inputFocused ? Theme.accent.opacity(0.65) : Theme.borderStrong, lineWidth: inputFocused ? 1.5 : 1)
                        )
                        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                )

                HStack(spacing: 8) {
                    Menu {
                        ForEach(model.agents) { a in
                            Button { model.selectAgent(a.id) } label: {
                                Label(a.name ?? a.id, systemImage: (model.currentAgent ?? model.agents.first?.id) == a.id ? "checkmark" : "person")
                            }
                        }
                    } label: {
                        ChipLabel(icon: "person.fill", text: model.agentName(model.currentAgent))
                    }
                    Button { showModelPicker = true } label: {
                        ChipLabel(icon: "cpu", text: model.modelName(model.currentModel ?? model.defaultModel))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Text("OpenCode")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .tracking(0.8)
                        .foregroundColor(Theme.faint)
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .background(
            LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg.opacity(0.96), Theme.bg], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func sendDraft() {
        let text = draft
        draft = ""
        model.send(text: text)
    }
}

struct ChipLabel: View {
    var icon: String? = nil
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundColor(Theme.accentLight)
            }
            Text(text).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .bold)).foregroundColor(Theme.faint)
        }
        .foregroundColor(Color(red: 0.82, green: 0.8, blue: 0.92))
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Theme.surface.opacity(0.95))
        .overlay(Capsule().stroke(Theme.borderStrong, lineWidth: 1))
        .clipShape(Capsule())
    }
}

struct MessageRow: View {
    let msg: ChatMessage

    var body: some View {
        if msg.isUser {
            UserBubble(msg: msg)
        } else if msg.isAssistant {
            AssistantBubble(msg: msg)
        } else if msg.type == "shell" {
            ShellCard(msg: msg)
        } else if let text = msg.text, !text.isEmpty {
            HStack {
                Text(text)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.muted)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.035))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Spacer(minLength: 0)
            }
        }
    }
}

struct UserBubble: View {
    let msg: ChatMessage

    var body: some View {
        HStack(alignment: .top) {
            Spacer(minLength: 42)
            VStack(alignment: .leading, spacing: 6) {
                if let t = msg.text, !t.isEmpty {
                    Text(t)
                        .font(.system(size: 15.5))
                        .foregroundColor(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !msg.files.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(msg.files) { f in
                            if let uri = f.uri, uri.hasPrefix("data:image"), let ui = decodeDataImage(uri) {
                                Image(uiImage: ui)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 52, height: 52)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                Label(f.name, systemImage: "doc")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.88))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.black.opacity(0.22))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(Theme.bubbleGradient)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color(red: 0.3, green: 0.11, blue: 0.58).opacity(0.35), radius: 12, y: 5)
        }
    }
}

func decodeDataImage(_ uri: String) -> UIImage? {
    guard let range = uri.range(of: "base64,") else { return nil }
    let b64 = String(uri[range.upperBound...])
    guard let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else { return nil }
    return UIImage(data: data)
}

struct AssistantBubble: View {
    @EnvironmentObject var model: AppModel
    let msg: ChatMessage

    private var headerText: String? {
        let ref = msg.model ?? model.streaming[msg.id]?.model
        let agent = msg.agent ?? model.streaming[msg.id]?.agent
        if ref == nil && agent == nil { return nil }
        let parts = [agent.map { model.agentName($0) }, ref.map { model.modelName($0) }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        let items = model.displayItems(for: msg)
        let streaming = model.isStreaming(msg)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                LogoBadge(size: 20)
                Text(headerText ?? "OpenCode")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Theme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if streaming {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.5).frame(width: 11, height: 11)
                        Text("отвечает…").font(.system(size: 10.5, weight: .medium)).foregroundColor(Theme.accentLight)
                    }
                }
            }
            ForEach(Array(items.enumerated()), id: \.offset) { pair in
                itemView(pair.element)
            }
            if let err = msg.error {
                Text(err)
                    .font(.footnote)
                    .foregroundColor(Color(red: 1, green: 0.72, blue: 0.78))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.pink.opacity(0.1))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.pink.opacity(0.25), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.098, green: 0.086, blue: 0.153), Theme.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(streaming ? Theme.accent.opacity(0.38) : Theme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }

    @ViewBuilder
    private func itemView(_ item: DisplayItem) -> some View {
        switch item.kind {
        case .text(let t):
            MarkdownView(text: t)
        case .reasoning(let t, let thinking):
            ReasoningView(text: t, thinking: thinking)
        case .tool(let tool):
            ToolCardView(tool: tool)
        case .placeholder:
            HStack(spacing: 8) {
                TypingDots()
                Text("Агент думает…").font(.caption).foregroundColor(Theme.muted)
            }
        }
    }
}

struct ReasoningView: View {
    let text: String
    let thinking: Bool
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Theme.faint)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.accentLight.opacity(0.85))
                    if thinking {
                        ProgressView().scaleEffect(0.5).frame(width: 11, height: 11)
                    }
                    Text(thinking ? "Размышляет…" : "Размышления")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(Theme.muted)
                    Spacer()
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                Text(text)
                    .font(Theme.mono)
                    .foregroundColor(Color(red: 0.69, green: 0.67, blue: 0.79))
                    .lineSpacing(3.5)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 11)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(Color.white.opacity(0.035))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ToolCardView: View {
    let tool: ToolCallInfo
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Theme.accent.opacity(0.16))
                            .frame(width: 28, height: 28)
                        Image(systemName: toolIcon(tool.name))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.accentLight)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tool.name)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.accentLight)
                        if !tool.summary.isEmpty {
                            Text(tool.summary)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(Theme.muted)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    statusView
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(Theme.faint)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                Divider().overlay(Theme.border)
                VStack(alignment: .leading, spacing: 8) {
                    if let input = tool.state.input, !input.displayText.isEmpty {
                        toolSection(title: "Вход", text: input.displayText, isError: false)
                    }
                    if let err = tool.state.error {
                        toolSection(title: "Ошибка", text: err, isError: true)
                    }
                    if let out = tool.state.output, !out.isEmpty {
                        toolSection(title: "Результат", text: out, isError: false)
                    }
                    if tool.state.input == nil, tool.state.error == nil, tool.state.output == nil {
                        Text("Нет данных").font(.caption).foregroundColor(Theme.faint)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
            }
        }
        .background(Color(red: 0.047, green: 0.04, blue: 0.078))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func toolIcon(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("shell") || n.contains("bash") || n.contains("exec") || n.contains("terminal") || n.contains("command") { return "terminal.fill" }
        if n.contains("write") || n.contains("edit") || n.contains("patch") || n.contains("apply") { return "square.and.pencil" }
        if n.contains("read") { return "doc.text.fill" }
        if n.contains("glob") || n.contains("list") || n.contains("find") || n.contains("dir") { return "folder.fill" }
        if n.contains("grep") || n.contains("search") || n.contains("web") || n.contains("fetch") { return "magnifyingglass" }
        if n.contains("task") || n.contains("agent") { return "person.2.fill" }
        return "wrench.and.screwdriver.fill"
    }

    @ViewBuilder
    private var statusView: some View {
        if tool.state.status == "completed" {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.green)
        } else if tool.state.status == "error" {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundColor(Theme.pink)
        } else {
            ProgressView().scaleEffect(0.55).frame(width: 14, height: 14)
        }
    }

    private func toolSection(title: String, text: String, isError: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundColor(Theme.faint)
            Text(String(text.prefix(8000)))
                .font(Theme.mono)
                .foregroundColor(isError ? Color(red: 1, green: 0.73, blue: 0.77) : Color(red: 0.8, green: 0.78, blue: 0.89))
                .lineSpacing(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(9)
                .background(Color(red: 0.027, green: 0.024, blue: 0.047))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

struct ShellCard: View {
    let msg: ChatMessage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("$").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(Theme.cyan)
                Text(msg.command ?? "")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(Color(red: 0.85, green: 0.83, blue: 0.94))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(msg.shellStatus == "running" ? "выполняется" : "код \(msg.exitCode ?? "")")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            if let out = msg.shellOutput, !out.isEmpty {
                Divider().overlay(Theme.border)
                Text(String(out.prefix(8000)))
                    .font(Theme.mono)
                    .foregroundColor(Color(red: 0.8, green: 0.78, blue: 0.89))
                    .lineSpacing(2)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(red: 0.051, green: 0.043, blue: 0.082))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct TypingDots: View {
    @State private var anim = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Theme.muted)
                    .frame(width: 6, height: 6)
                    .opacity(anim ? 1 : 0.25)
                    .animation(.easeInOut(duration: 0.8).repeatForever().delay(Double(i) * 0.18), value: anim)
            }
        }
        .padding(.vertical, 4)
        .onAppear { anim = true }
    }
}

struct EmptyChatView: View {
    @EnvironmentObject var model: AppModel
    let onSuggest: (String) -> Void

    private let suggestions: [(icon: String, title: String, subtitle: String, prompt: String)] = [
        ("folder.fill", "Что в проекте?", "Краткий обзор рабочей папки", "Расскажи, что находится в этом проекте"),
        ("sparkles", "План улучшений", "Идеи, что можно улучшить", "Предложи план улучшений для этого проекта"),
        ("ladybug.fill", "Проверить код", "Найти и исправить ошибки", "Проверь код на ошибки и исправь их"),
    ]

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.22))
                    .frame(width: 132, height: 132)
                    .blur(radius: 26)
                LogoBadge(size: 68)
            }
            .padding(.bottom, 2)

            VStack(spacing: 6) {
                Text("Чем помочь?")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(Theme.text)
                Text("Спросите что угодно или попросите агента изменить код.\nРабочая папка: \(model.project?.displayName ?? "проект")")
                    .font(.footnote)
                    .foregroundColor(Theme.muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .padding(.horizontal, 18)
            }

            VStack(spacing: 9) {
                ForEach(suggestions, id: \.title) { s in
                    Button { onSuggest(s.prompt) } label: {
                        HStack(spacing: 11) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Theme.accent.opacity(0.16))
                                    .frame(width: 36, height: 36)
                                Image(systemName: s.icon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.accentLight)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.title)
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                Text(s.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Theme.faint)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Theme.surface.opacity(0.92))
                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }
}
