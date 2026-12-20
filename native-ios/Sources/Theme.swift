import SwiftUI
import UIKit

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

enum Theme {
    static let bg = Color(red: 0.039, green: 0.035, blue: 0.063)
    static let bgSoft = Color(red: 0.059, green: 0.051, blue: 0.09)
    static let surface = Color(red: 0.075, green: 0.067, blue: 0.114)
    static let surface2 = Color(red: 0.106, green: 0.094, blue: 0.161)
    static let surface3 = Color(red: 0.141, green: 0.125, blue: 0.22)
    static let border = Color.white.opacity(0.09)
    static let borderStrong = Color.white.opacity(0.16)
    static let text = Color(red: 0.949, green: 0.941, blue: 0.98)
    static let muted = Color(red: 0.608, green: 0.584, blue: 0.71)
    static let faint = Color(red: 0.435, green: 0.412, blue: 0.533)
    static let accent = Color(red: 0.545, green: 0.361, blue: 0.965)
    static let accentLight = Color(red: 0.769, green: 0.71, blue: 0.992)
    static let indigo = Color(red: 0.388, green: 0.4, blue: 0.945)
    static let cyan = Color(red: 0.133, green: 0.827, blue: 0.933)
    static let green = Color(red: 0.204, green: 0.827, blue: 0.6)
    static let pink = Color(red: 0.984, green: 0.443, blue: 0.522)
    static let amber = Color(red: 0.984, green: 0.749, blue: 0.141)

    static let accentGradient = LinearGradient(
        colors: [Color(red: 0.545, green: 0.361, blue: 0.965), Color(red: 0.357, green: 0.157, blue: 0.706), Color(red: 0.31, green: 0.275, blue: 0.898)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let logoGradient = LinearGradient(
        colors: [Color(red: 0.545, green: 0.361, blue: 0.965), Color(red: 0.388, green: 0.4, blue: 0.945), Color(red: 0.133, green: 0.827, blue: 0.933)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let bubbleGradient = LinearGradient(
        colors: [Color(red: 0.486, green: 0.227, blue: 0.929), Color(red: 0.357, green: 0.129, blue: 0.714)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let mono = Font.system(size: 12.5, weight: .regular, design: .monospaced)
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            LinearGradient(
                colors: [Color(red: 0.067, green: 0.055, blue: 0.114), Theme.bg, Color(red: 0.027, green: 0.024, blue: 0.047)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(colors: [Theme.accent.opacity(0.18), .clear], center: .init(x: 0.08, y: 0.0), startRadius: 10, endRadius: 380)
            RadialGradient(colors: [Theme.cyan.opacity(0.07), .clear], center: .init(x: 1.0, y: 0.22), startRadius: 10, endRadius: 340)
        }
        .ignoresSafeArea()
    }
}

struct LogoBadge: View {
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
                .fill(Theme.logoGradient)
                .frame(width: size, height: size)
                .shadow(color: Color(red: 0.43, green: 0.16, blue: 0.85).opacity(0.45), radius: size * 0.2, x: 0, y: size * 0.12)
            Image(systemName: "chevron.right")
                .font(.system(size: size * 0.34, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .offset(x: -size * 0.11, y: 0)
            RoundedRectangle(cornerRadius: size * 0.035)
                .fill(Color.white)
                .frame(width: size * 0.24, height: size * 0.075)
                .offset(x: size * 0.15, y: size * 0.12)
        }
    }
}

func friendlyError(_ error: Error) -> String {
    if let e = error as? APIError { return e.message }
    let ns = error as NSError
    if ns.domain == NSURLErrorDomain {
        if ns.code == NSURLErrorTimedOut { return "Сервер не отвечает. Попробуйте ещё раз." }
        return "Сервер недоступен. Проверьте соединение."
    }
    return error.localizedDescription
}

func relativeTime(_ ms: Double?) -> String {
    guard let ms, ms > 0 else { return "" }
    let diff = Date().timeIntervalSince1970 - ms / 1000
    if diff < 60 { return "сейчас" }
    if diff < 3600 { return "\(Int(diff / 60)) мин" }
    if diff < 86400 { return "\(Int(diff / 3600)) ч" }
    if diff < 7 * 86400 { return "\(Int(diff / 86400)) дн" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "ru_RU")
    f.dateFormat = "d MMM"
    return f.string(from: Date(timeIntervalSince1970: ms / 1000))
}
