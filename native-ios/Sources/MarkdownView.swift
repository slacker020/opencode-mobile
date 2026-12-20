import SwiftUI
import UIKit

struct MDBlock {
    enum Kind {
        case paragraph(String)
        case heading(String, Int)
        case bullet(String)
        case numbered(String, Int)
        case code(String, String)
    }
    let kind: Kind
}

struct MarkdownView: View {
    let text: String

    var body: some View {
        let blocks = Self.parse(text)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { pair in
                blockView(pair.element)
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MDBlock) -> some View {
        switch block.kind {
        case .paragraph(let t):
            inlineText(t)
                .font(.system(size: 15.5))
                .foregroundColor(Theme.text)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        case .heading(let t, let level):
            inlineText(t)
                .font(.system(size: headingSize(level), weight: .bold))
                .foregroundColor(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        case .bullet(let t):
            HStack(alignment: .top, spacing: 8) {
                Text("•").font(.system(size: 15.5, weight: .bold)).foregroundColor(Theme.accentLight)
                inlineText(t)
                    .font(.system(size: 15.5))
                    .foregroundColor(Theme.text)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .numbered(let t, let n):
            HStack(alignment: .top, spacing: 6) {
                Text("\(n).").font(.system(size: 15.5, weight: .semibold)).foregroundColor(Theme.accentLight)
                inlineText(t)
                    .font(.system(size: 15.5))
                    .foregroundColor(Theme.text)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .code(let lang, let code):
            CodeBlockView(lang: lang, code: code)
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        level <= 1 ? 19 : (level == 2 ? 17 : 15.5)
    }

    private func inlineText(_ s: String) -> Text {
        if let attr = try? AttributedString(markdown: s, options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attr)
        }
        return Text(s)
    }

    static func parse(_ src: String) -> [MDBlock] {
        let lines = src.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [MDBlock] = []
        var para: [String] = []
        var i = 0
        func flush() {
            if !para.isEmpty {
                blocks.append(MDBlock(kind: .paragraph(para.joined(separator: "\n"))))
                para = []
            }
        }
        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                flush()
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[i])
                    i += 1
                }
                blocks.append(MDBlock(kind: .code(lang, code.joined(separator: "\n"))))
                i += 1
                continue
            }
            if trimmed.isEmpty { flush(); i += 1; continue }
            if trimmed.hasPrefix("#") {
                var level = 0
                for ch in trimmed {
                    if ch == "#" { level += 1 } else { break }
                }
                if level > 0, level <= 6, trimmed.dropFirst(level).hasPrefix(" ") {
                    flush()
                    blocks.append(MDBlock(kind: .heading(String(trimmed.dropFirst(level)).trimmingCharacters(in: .whitespaces), level)))
                    i += 1
                    continue
                }
            }
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
                flush()
                blocks.append(MDBlock(kind: .bullet(String(trimmed.dropFirst(2)))))
                i += 1
                continue
            }
            if let r = orderedPrefix(trimmed) {
                flush()
                blocks.append(MDBlock(kind: .numbered(r.text, r.number)))
                i += 1
                continue
            }
            para.append(line)
            i += 1
        }
        flush()
        return blocks
    }

    private static func orderedPrefix(_ s: String) -> (number: Int, text: String)? {
        let parts = s.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2 else { return nil }
        let first = String(parts[0])
        if first.hasSuffix("."), let n = Int(first.dropLast()), n > 0, n < 1000 {
            return (n, String(parts[1]))
        }
        return nil
    }
}

struct CodeBlockView: View {
    let lang: String
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(lang.isEmpty ? "CODE" : lang.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.5)
                    .foregroundColor(Theme.faint)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
                } label: {
                    Text(copied ? "Готово" : "Копировать")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.accentLight)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .padding(.vertical, 5)
            .background(Color(red: 0.071, green: 0.063, blue: 0.11))
            Divider().overlay(Theme.border)
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundColor(Color(red: 0.86, green: 0.85, blue: 0.94))
                    .lineSpacing(2)
                    .padding(12)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .background(Color(red: 0.027, green: 0.024, blue: 0.047))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
