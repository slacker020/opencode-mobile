import SwiftUI

struct ModelPickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private func rank(_ m: ModelInfo) -> Int {
        if m.providerID == "opencode-go" { return 0 }
        if m.providerID == "opencode" { return 1 }
        return 2
    }

    private var ordered: [ModelInfo] {
        let base = model.models.enumerated().sorted { a, b in
            let ra = rank(a.element), rb = rank(b.element)
            if ra != rb { return ra < rb }
            return a.offset < b.offset
        }.map { $0.element }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return base }
        return base.filter { m in
            (m.name ?? "").lowercased().contains(q) || m.id.lowercased().contains(q) || (m.modelID ?? "").lowercased().contains(q) || m.providerID.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 9) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundColor(Theme.muted)
                            TextField("Поиск модели…", text: $query)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(size: 16))
                                .foregroundColor(Theme.text)
                            if !query.isEmpty {
                                Button { query = "" } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundColor(Theme.faint)
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 12)
                        .background(Theme.surface2)
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.borderStrong, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        if model.models.contains(where: { $0.providerID == "opencode-go" }) {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal.fill").font(.system(size: 11)).foregroundColor(Theme.accentLight)
                                Text("Сверху - модели твоей подписки OpenCode Go")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(Theme.muted)
                                Spacer()
                            }
                            .padding(.horizontal, 4)
                            .padding(.bottom, 2)
                        }

                        if ordered.isEmpty {
                            Text(model.models.isEmpty ? "Сервер не вернул список моделей" : "Модели не найдены")
                                .font(.subheadline)
                                .foregroundColor(Theme.muted)
                                .padding(.top, 34)
                        } else {
                            ForEach(ordered, id: \.uid) { m in
                                ModelRowView(m: m, current: model.currentModel ?? model.defaultModel, subtitle: model.modelSubtitle(m)) { ref in
                                    model.selectModel(ref)
                                    dismiss()
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.immediately)
                .simultaneousGesture(TapGesture().onEnded { hideKeyboard() })
            }
            .navigationTitle("Модель")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }.foregroundColor(Theme.accentLight).fontWeight(.semibold)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Готово") { hideKeyboard() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.accentLight)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct ModelRowView: View {
    let m: ModelInfo
    let current: ModelRef?
    let subtitle: String
    let onSelect: (ModelRef) -> Void

    private var selectedMain: Bool {
        guard let cur = current else { return false }
        return cur.providerID == m.providerID && (cur.id == m.id || cur.id == m.modelID)
    }

    private var isSubscription: Bool { m.providerID == "opencode-go" }
    private var isFree: Bool { m.providerID == "opencode" }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                onSelect(m.defaultRef)
            } label: {
                HStack(alignment: .top, spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.accent.opacity(selectedMain ? 0.32 : 0.14))
                            .frame(width: 34, height: 34)
                        Image(systemName: "cpu")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.accentLight)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(m.displayName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Theme.text)
                                .multilineTextAlignment(.leading)
                            badge
                        }
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundColor(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: selectedMain ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18))
                        .foregroundColor(selectedMain ? Theme.accentLight : Theme.faint.opacity(0.45))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let variants = m.variants, !variants.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("ВАРИАНТ")
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(Theme.faint)
                        ForEach(variants) { v in
                            variantButton(v)
                        }
                    }
                    .padding(.leading, 45)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(selectedMain ? Color(red: 0.13, green: 0.105, blue: 0.22) : Theme.surface.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(selectedMain ? Theme.accent.opacity(0.55) : Theme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    @ViewBuilder
    private var badge: some View {
        if isSubscription {
            Text("ПОДПИСКА")
                .font(.system(size: 9, weight: .bold))
                .tracking(0.4)
                .foregroundColor(Theme.accentLight)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Theme.accent.opacity(0.22))
                .clipShape(Capsule())
        } else if isFree {
            Text("БЕСПЛАТНО")
                .font(.system(size: 9, weight: .bold))
                .tracking(0.4)
                .foregroundColor(Theme.green)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(Theme.green.opacity(0.14))
                .clipShape(Capsule())
        }
    }

    private func variantButton(_ v: ModelVariant) -> some View {
        let active = selectedMain && current?.variant == v.id
        return Button {
            onSelect(ModelRef(id: m.id, providerID: m.providerID, variant: v.id))
        } label: {
            Text(v.id)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(active ? .white : Color(red: 0.8, green: 0.78, blue: 0.9))
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(active ? Theme.accent.opacity(0.45) : Theme.surface2)
                .overlay(Capsule().stroke(active ? Theme.accent.opacity(0.8) : Theme.border, lineWidth: 1))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct PermissionSheet: View {
    @EnvironmentObject var model: AppModel
    let perm: PermissionRequest

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Агенту нужно ваше разрешение")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(Theme.text)
                    if let action = perm.action, !action.isEmpty {
                        Text(action)
                            .font(.system(size: 14, weight: .medium, design: .monospaced))
                            .foregroundColor(Color(red: 0.87, green: 0.82, blue: 1))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Theme.accent.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if let res = perm.resources, !res.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("РЕСУРСЫ")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(0.6)
                                .foregroundColor(Theme.faint)
                            Text(res.joined(separator: "\n"))
                                .font(Theme.mono)
                                .foregroundColor(Color(red: 0.8, green: 0.78, blue: 0.89))
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(red: 0.04, green: 0.035, blue: 0.07))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    if let msg = perm.message, !msg.isEmpty {
                        Text(msg)
                            .font(.subheadline)
                            .foregroundColor(Color(red: 0.79, green: 0.765, blue: 0.88))
                    }
                    VStack(spacing: 8) {
                        Button { model.replyPermission(perm, decision: "once") } label: {
                            Text("Разрешить")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Theme.accentGradient)
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)
                        Button { model.replyPermission(perm, decision: "always") } label: {
                            Text("Всегда разрешать")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundColor(Theme.text)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Theme.surface2)
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.border, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)
                        Button { model.replyPermission(perm, decision: "reject") } label: {
                            Text("Отклонить")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundColor(Color(red: 1, green: 0.7, blue: 0.75))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Theme.pink.opacity(0.1))
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.pink.opacity(0.25), lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Запрос разрешения")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Закрыть") { model.activePermission = nil }.foregroundColor(Theme.accentLight)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}
