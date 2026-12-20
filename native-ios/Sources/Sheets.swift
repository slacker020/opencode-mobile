import SwiftUI

struct ModelPickerSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filtered: [ModelInfo] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return model.models }
        return model.models.filter { m in
            (m.name ?? "").lowercased().contains(q) || m.id.lowercased().contains(q) || (m.modelID ?? "").lowercased().contains(q) || m.providerID.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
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
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Theme.surface2)
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(Theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .padding(.bottom, 4)

                    if filtered.isEmpty {
                        Text(model.models.isEmpty ? "Сервер не вернул список моделей" : "Модели не найдены")
                            .font(.subheadline)
                            .foregroundColor(Theme.muted)
                            .padding(.top, 30)
                    } else {
                        ForEach(filtered, id: \.uid) { m in
                            ModelRowView(m: m, current: model.currentModel ?? model.defaultModel, subtitle: model.modelSubtitle(m)) { ref in
                                model.selectModel(ref)
                                dismiss()
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Модель")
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

struct ModelRowView: View {
    let m: ModelInfo
    let current: ModelRef?
    let subtitle: String
    let onSelect: (ModelRef) -> Void

    private var selectedMain: Bool {
        guard let cur = current else { return false }
        return cur.providerID == m.providerID && (cur.id == m.id || cur.id == m.modelID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                onSelect(m.defaultRef)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, (m.variants?.isEmpty ?? true) ? 10 : 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let variants = m.variants, !variants.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("ВАРИАНТ")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(Theme.faint)
                        ForEach(variants) { v in
                            variantButton(v)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 9)
                }
            }
        }
        .background(selectedMain ? Theme.accent.opacity(0.15) : Theme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(selectedMain ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func variantButton(_ v: ModelVariant) -> some View {
        let active = selectedMain && current?.variant == v.id
        return Button {
            onSelect(ModelRef(id: m.id, providerID: m.providerID, variant: v.id))
        } label: {
            Text(v.id)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(active ? .white : Color(red: 0.79, green: 0.765, blue: 0.88))
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(active ? Theme.accent.opacity(0.35) : Theme.surface2)
                .overlay(Capsule().stroke(active ? Theme.accent.opacity(0.7) : Theme.border, lineWidth: 1))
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
