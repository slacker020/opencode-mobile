import SwiftUI
import UIKit

struct ChatView: View {
    @EnvironmentObject var model: AppModel
    @State private var draft = ""
    @State private var showSessions = false
    @State private var showModelPicker = false
    @State private var showSettings = false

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
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                if !model.online {
                    HStack(spacing: 6) {
                        Image(systemName: "wifi.exclamationmark")
                        Text("Соединение с сервером потеряно. Переподключаемся…")
                        Spacer()
                    }
                    .font(.caption)
                    .foregroundColor(Color(red: 1, green: 0.76, blue: 0.8))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Theme.pink.opacity(0.13))
                }
                messagesList
                composer
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button { showSessions = true } label: {
                    Image(systemName: "sidebar.left").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.text)
                }
            }
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        if model.busy { ProgressView().scaleEffect(0.55).frame(width: 10, height: 10) }
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundColor(!model.online ? Theme.pink : (model.busy ? Theme.accentLight : Theme.muted))
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: 210)
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Menu {
                    Button { showSettings = true } label: { Label("Сервер и настройки", systemImage: "gearshape") }
                    Button { Task { await model.loadSessions() } } label: { Label("Обновить сессии", systemImage: "arrow.clockwise") }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.system(size: 17, weight: .semibold)).foregroundColor(Theme.text)
                }
                Button { model.newChat() } label: {
                    Image(systemName: "square.and.pencil").font(.system(size: 16, weight: .bold)).foregroundColor(Theme.accentLight)
                        .frame(width: 36, height: 34)
                        .background(Theme.accent.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
            }
        }
        .toolbarBackground(Theme.bg.opacity(0.97), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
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
            .scrollDismissesKeyboard(.interactively)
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

            HStack(alignment: .bottom, spacing: 4) {
                TextField("Спросите что угодно…", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.system(size: 16))
                    .foregroundColor(Theme.text)
                    .tint(Theme.accentLight)
                    .padding(.leading, 12)
                    .padding(.vertical, 10)
                if model.busy {
                    Button { model.interrupt() } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(red: 1, green: 0.76, blue: 0.8))
                            .frame(width: 40, height: 40)
                            .background(Theme.pink.opacity(0.15))
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Theme.pink.opacity(0.3), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Button(action: sendDraft) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(Theme.accentGradient)
                        .clipShape(Circle())
                        .opacity(canSend ? 1 : 0.35)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .padding(.trailing, 4)
                .padding(.bottom, 3)
            }
            .background(
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .fill(Theme.surface2)
                    .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(Theme.borderStrong, lineWidth: 1))
            )

            HStack(spacing: 8) {
                Menu {
                    ForEach(model.agents) { a in
                        Button { model.selectAgent(a.id) } label: {
                            Label(a.name ?? a.id, systemImage: (model.currentAgent ?? model.agents.first?.id) == a.id ? "checkmark" : "person")
                        }
                    }
                } label: {
                    ChipLabel(text: model.agentName(model.currentAgent))
                }
                Button { showModelPicker = true } label: {
                    ChipLabel(text: model.modelName(model.currentModel ?? model.defaultModel))
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 2)
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .background(Theme.bg)
    }

    private func sendDraft() {
        let text = draft
        draft = ""
        model.send(text: text)
    }
}

struct ChipLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 4) {
            Text(text).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundColor(Theme.faint)
        }
        .foregroundColor(Color(red: 0.79, green: 0.765, blue: 0.88))
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 999).stroke(Theme.border, lineWidth: 1))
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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.bubbleGradient)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color(red: 0.3, green: 0.11, blue: 0.58).opacity(0.35), radius: 10, y: 4)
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

    var body: some View {
        let items = model.displayItems(for: msg)
        VStack(alignment: .leading, spacing: 8) {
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(model.isStreaming(msg) ? Theme.accent.opacity(0.32) : Theme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            TypingDots()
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
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Theme.faint)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                    if thinking {
                        ProgressView().scaleEffect(0.55).frame(width: 12, height: 12)
                    }
                    Text(thinking ? "Размышляет…" : "Размышления")
                        .font(.system(size: 12.5))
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
                    .foregroundColor(Color(red: 0.66, green: 0.64, blue: 0.76))
                    .lineSpacing(3)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(Color.white.opacity(0.03))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                HStack(spacing: 7) {
                    Image(systemName: "terminal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.muted)
                    Text(tool.name)
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.accentLight)
                    Text(tool.summary)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    statusView
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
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
        .background(Color(red: 0.051, green: 0.043, blue: 0.082))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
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

    private let suggestions = [
        "Расскажи, что находится в этом проекте",
        "Предложи план улучшений для этого проекта",
        "Проверь код на ошибки и исправь их",
    ]

    var body: some View {
        VStack(spacing: 14) {
            LogoBadge(size: 62)
                .padding(.bottom, 4)
            Text("Чем помочь?")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.text)
            Text("Спросите что угодно или попросите агента изменить код. Рабочая папка: \(model.project?.displayName ?? "проект").")
                .font(.footnote)
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            VStack(spacing: 8) {
                ForEach(suggestions, id: \.self) { s in
                    Button { onSuggest(s) } label: {
                        Text(s)
                            .font(.system(size: 13))
                            .foregroundColor(Color(red: 0.85, green: 0.83, blue: 0.94))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Theme.surface)
                            .overlay(Capsule().stroke(Theme.borderStrong, lineWidth: 1))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }
}
