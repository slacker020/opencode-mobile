import SwiftUI

struct ConnectView: View {
    @EnvironmentObject var model: AppModel
    @State private var link = ""
    @State private var password = ""
    @State private var showHelp = false

    private var appTitle: Text {
        Text("OpenCode ").font(.system(size: 29, weight: .heavy, design: .rounded)).foregroundColor(Theme.text)
        + Text("Mobile").font(.system(size: 29, weight: .heavy, design: .rounded)).foregroundColor(Theme.accentLight)
    }

    private var needsPassword: Bool {
        let v = link.trimmingCharacters(in: .whitespacesAndNewlines)
        return !v.isEmpty && !v.contains("/auth/connect/")
    }

    var body: some View {
        ZStack {
            background
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: 34)
                    LogoBadge(size: 76)
                        .padding(.bottom, 18)
                    appTitle
                    Text("ИИ-агент для кода в кармане. Подключитесь к своему серверу OpenCode - и работайте с сессиями, инструментами и изменениями файлов прямо с телефона.")
                        .font(.subheadline)
                        .foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.top, 10)
                        .padding(.horizontal, 6)

                    featureChips
                        .padding(.top, 16)

                    card
                        .padding(.top, 16)

                    helpSection
                        .padding(.top, 18)

                    Text("OpenCode Native · SwiftUI для OpenCode V2")
                        .font(.caption2)
                        .foregroundColor(Theme.faint)
                        .padding(.top, 22)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .simultaneousGesture(TapGesture().onEnded { hideKeyboard() })
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.075, green: 0.063, blue: 0.125), Color(red: 0.031, green: 0.027, blue: 0.051)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(colors: [Theme.accent.opacity(0.38), .clear], center: .init(x: 0.2, y: 0.02), startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Theme.cyan.opacity(0.16), .clear], center: .init(x: 0.98, y: 0.12), startRadius: 10, endRadius: 360)
        }
        .ignoresSafeArea()
    }

    private var featureChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                featureChip("bubble.left.fill", "Чаты")
                featureChip("wrench.and.screwdriver.fill", "Инструменты")
                featureChip("folder.fill", "Папки")
                featureChip("checkmark.seal.fill", "Подписка")
            }
            .padding(.horizontal, 2)
        }
    }

    private func featureChip(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.accentLight)
            Text(text).font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(red: 0.8, green: 0.78, blue: 0.9)).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Theme.surface.opacity(0.85))
        .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
        .clipShape(Capsule())
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ссылка сопряжения или адрес сервера")
                .font(.caption.weight(.semibold))
                .foregroundColor(Color(red: 0.79, green: 0.765, blue: 0.88))
                .padding(.leading, 2)

            TextField("https://…/auth/connect/… или https://server.example", text: $link)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(.system(size: 16))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .background(inputBackground)
                .onChange(of: link) { _ in model.connectError = nil }

            if needsPassword {
                SecureField("Пароль сервера", text: $password)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 16))
                    .foregroundColor(Theme.text)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 14)
                    .background(inputBackground)
                    .onSubmit { submit() }
            }

            if let err = model.connectError {
                Text(err)
                    .font(.footnote)
                    .foregroundColor(Color(red: 1.0, green: 0.76, blue: 0.8))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.pink.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.pink.opacity(0.3), lineWidth: 1))
                    .cornerRadius(12)
            }

            Button(action: submit) {
                HStack(spacing: 8) {
                    if model.connecting { ProgressView().tint(.white) }
                    Text(model.connecting ? "Подключаемся…" : "Подключиться")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Theme.accentGradient)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Color(red: 0.43, green: 0.16, blue: 0.85).opacity(0.35), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .disabled(model.connecting || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(model.connecting || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.55 : 1)
            .padding(.top, 6)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.surface.opacity(0.88))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.borderStrong, lineWidth: 1))
        )
    }

    private var inputBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color(red: 0.055, green: 0.047, blue: 0.09))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.borderStrong, lineWidth: 1))
    }

    private var helpSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showHelp.toggle() }
            } label: {
                HStack {
                    Text("Где взять ссылку или пароль?")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(Theme.accentLight)
                    Spacer()
                    Image(systemName: showHelp ? "minus" : "plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(Theme.muted)
                }
                .padding(.vertical, 12)
            }
            .buttonStyle(.plain)

            if showHelp {
                VStack(alignment: .leading, spacing: 10) {
                    helpRow(title: "Ссылка сопряжения.", text: "На сервере выполните opencode pair и вставьте ссылку выше. Она действует 5 минут и работает один раз, а вход сохраняется надолго.")
                    helpRow(title: "Адрес и пароль.", text: "Подойдут для постоянного доступа: укажите URL сервера и пароль из переменной OPENCODE_PASSWORD.")
                    helpRow(title: "Текущий сервер.", text: "Адрес: https://31.59.121.132.sslip.io - пароль тот же, что вы вводили в веб-версии.")
                }
                .padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 4)
        .overlay(Divider(), alignment: .top)
    }

    private func helpRow(title: String, text: String) -> some View {
        let t = Text(title).font(.footnote.weight(.semibold)).foregroundColor(Color(red: 0.85, green: 0.83, blue: 0.94)) + Text(" " + text).font(.footnote).foregroundColor(Theme.muted)
        return t.lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }

    private func submit() {
        Task { await model.connect(raw: link, password: password) }
    }
}
