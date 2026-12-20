import SwiftUI

@main
struct OpenCodeNativeApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if model.conn != nil && model.serverInfo != nil && !model.booting {
                NavigationStack {
                    ChatView()
                }
            } else if model.booting {
                ZStack {
                    AppBackground()
                    VStack(spacing: 18) {
                        LogoBadge(size: 74)
                        ProgressView().tint(Theme.accentLight)
                        Text("Подключение к серверу…")
                            .font(.subheadline)
                            .foregroundColor(Theme.muted)
                    }
                }
            } else {
                ConnectView()
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.accentLight)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast)
                    .font(.footnote.weight(.medium))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Theme.surface2)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.borderStrong, lineWidth: 1))
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.45), radius: 16, y: 6)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 104)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.toast)
        .onChange(of: scenePhase) { phase in
            if phase == .active { model.appBecameActive() }
        }
    }
}
