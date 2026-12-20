import Foundation

// MARK: - Гибкий JSON

enum JSONValue: Decodable {
    case string(String), number(Double), bool(Bool), object([String: JSONValue]), array([JSONValue]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null; return }
        if let b = try? c.decode(Bool.self) { self = .bool(b); return }
        if let n = try? c.decode(Double.self) { self = .number(n); return }
        if let s = try? c.decode(String.self) { self = .string(s); return }
        if let a = try? c.decode([JSONValue].self) { self = .array(a); return }
        if let o = try? c.decode([String: JSONValue].self) { self = .object(o); return }
        self = .null
    }

    var string: String? { if case .string(let s) = self { return s }; return nil }
    var double: Double? { if case .number(let n) = self { return n }; return nil }
    var int: Int? { if case .number(let n) = self { return Int(n) }; return nil }
    var bool: Bool? { if case .bool(let b) = self { return b }; return nil }
    var object: [String: JSONValue]? { if case .object(let o) = self { return o }; return nil }
    var array: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    subscript(key: String) -> JSONValue? { object?[key] }

    var jsonObject: Any {
        switch self {
        case .string(let s): return s
        case .number(let n): return n
        case .bool(let b): return b
        case .null: return NSNull()
        case .array(let a): return a.map { $0.jsonObject }
        case .object(let o): return o.mapValues { $0.jsonObject }
        }
    }

    var displayText: String {
        switch self {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "true" : "false"
        case .null: return ""
        case .array, .object:
            if let d = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.prettyPrinted, .sortedKeys]), let s = String(data: d, encoding: .utf8) { return s }
            return ""
        }
    }

    var oneLine: String {
        switch self {
        case .string(let s): return s.replacingOccurrences(of: "\n", with: " ")
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "true" : "false"
        case .null: return ""
        default: return displayText.replacingOccurrences(of: "\n", with: " ")
        }
    }
}

// MARK: - Ошибки и обёртки

struct APIError: LocalizedError {
    let message: String
    let status: Int
    var errorDescription: String? { message }
}

struct EmptyResponse: Decodable {
    init() {}
    init(from decoder: Decoder) throws {}
}

struct DataBox<T: Decodable>: Decodable {
    let data: T
}

struct Connection: Codable, Equatable {
    var url: String
    var password: String
}

// MARK: - API-модели

struct ServerInfo: Decodable {
    let version: String?
    let hostname: String?
}

struct Project: Decodable, Identifiable, Hashable {
    let id: String
    let canonical: String
    var name: String?

    var displayName: String {
        if let n = name, !n.isEmpty { return n }
        return Self.basename(canonical)
    }

    static func basename(_ p: String) -> String {
        let parts = p.replacingOccurrences(of: "\\", with: "/").split(separator: "/")
        return parts.last.map(String.init) ?? p
    }
}

struct LocationInfo: Decodable {
    struct LocProject: Decodable { let id: String? }
    let directory: String
    let project: LocProject?
}

struct LocationRef: Codable {
    let directory: String
}

struct ModelRef: Codable, Hashable {
    var id: String
    var providerID: String
    var variant: String?
}

struct ModelVariant: Decodable, Identifiable {
    let id: String
}

struct ModelLimit: Decodable {
    let context: Int?
}

struct ModelExperimental: Decodable {
    let defaultVariant: String?
}

struct ModelInfo: Decodable {
    let id: String
    let modelID: String?
    let providerID: String
    let name: String?
    let variants: [ModelVariant]?
    let limit: ModelLimit?
    let experimental: ModelExperimental?

    var uid: String { providerID + "/" + id }
    var displayName: String { name ?? id }
    var defaultRef: ModelRef { ModelRef(id: id, providerID: providerID, variant: nil) }

    func matches(_ ref: ModelRef?) -> Bool {
        guard let ref else { return false }
        return providerID == ref.providerID && (id == ref.id || modelID == ref.id)
    }
}

struct AgentInfo: Decodable, Identifiable {
    let id: String
    let name: String?
    let description: String?
    let hidden: Bool?
    let mode: String?
}

struct SessionTime: Decodable {
    let created: Double?
    let updated: Double?
}

struct SessionItem: Decodable, Identifiable {
    let id: String
    var title: String?
    var time: SessionTime?
    var model: ModelRef?
    var agent: String?
}

struct SessionDetail: Decodable {
    let id: String
    var title: String?
    var agent: String?
    var model: ModelRef?
    var time: SessionTime?
}

struct ActiveEntry: Decodable {
    let type: String?
}

struct PermissionRequest: Decodable, Identifiable {
    let id: String
    let sessionID: String
    let action: String?
    let resources: [String]?
    let message: String?

    init(id: String, sessionID: String, action: String?, resources: [String]?, message: String?) {
        self.id = id; self.sessionID = sessionID; self.action = action; self.resources = resources; self.message = message
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sessionID = (try? c.decode(String.self, forKey: .sessionID)) ?? ""
        action = try? c.decodeIfPresent(String.self, forKey: .action)
        resources = try? c.decodeIfPresent([String].self, forKey: .resources)
        message = try? c.decodeIfPresent(String.self, forKey: .message)
    }

    enum CodingKeys: String, CodingKey { case id, sessionID, action, resources, message }
}

struct SSEEvent: Decodable {
    let type: String
    let data: JSONValue?
}

struct FSEntry: Decodable, Identifiable {
    let path: String
    let type: String

    var id: String { path }
    var cleanPath: String { path.hasSuffix("/") ? String(path.dropLast()) : path }
    var name: String {
        let p = cleanPath.replacingOccurrences(of: "\\", with: "/")
        return p.split(separator: "/").last.map(String.init) ?? p
    }
    var isDirectory: Bool { type == "directory" }
}

func normPath(_ p: String) -> String {
    p.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
}

func joinPath(_ dir: String, _ name: String) -> String {
    if dir.hasSuffix("/") || dir.hasSuffix("\\") { return dir + name }
    let sep = (dir.contains("\\") && !dir.contains("/")) ? "\\" : "/"
    return dir + sep + name
}

func parentDirectory(_ p: String) -> String {
    var s = p
    while s.count > 1 && (s.hasSuffix("/") || s.hasSuffix("\\")) { s.removeLast() }
    guard let idx = s.lastIndex(where: { $0 == "/" || $0 == "\\" }) else { return p }
    let parent = String(s[..<idx])
    if parent.isEmpty { return "/" }
    if parent.count == 2, parent.hasSuffix(":") { return parent + "\\" }
    return parent
}

func shellQuote(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

// MARK: - Сообщения чата

struct FileAttachment: Identifiable {
    let id = UUID()
    let name: String
    let mime: String?
    let uri: String?
}

struct ToolStateInfo {
    var status: String = "running"
    var input: JSONValue?
    var output: String?
    var error: String?
}

struct ToolCallInfo: Identifiable {
    let id: String
    let name: String
    var state: ToolStateInfo

    var summary: String {
        guard let input = state.input else { return "" }
        if let s = input.string { return String(s.replacingOccurrences(of: "\n", with: " ").prefix(140)) }
        if let o = input.object {
            for key in ["command", "path", "filePath", "file_path", "pattern", "query", "url", "description", "name", "prompt", "task", "directory"] {
                if let v = o[key]?.string, !v.isEmpty { return String(v.replacingOccurrences(of: "\n", with: " ").prefix(140)) }
            }
        }
        return String(input.oneLine.prefix(120))
    }
}

enum AssistantBlock {
    case text(String)
    case reasoning(String)
    case tool(ToolCallInfo)
}

struct ChatMessage: Identifiable {
    let id: String
    let type: String
    var text: String?
    var files: [FileAttachment] = []
    var content: [AssistantBlock] = []
    var error: String?
    var command: String?
    var shellOutput: String?
    var shellStatus: String?
    var exitCode: String?
    var model: ModelRef?
    var agent: String?
    var createdAt: Double = 0

    var isUser: Bool { type == "user" }
    var isAssistant: Bool { type == "assistant" }
}

struct StreamBlock {
    let type: String
    let ordinal: Int
    var text: String
    var done: Bool
}

struct StreamState {
    var blocks: [StreamBlock] = []
    var model: ModelRef?
    var agent: String?
}

func decodeModelRef(_ value: JSONValue?) -> ModelRef? {
    guard let o = value?.object, let id = o["id"]?.string, let provider = o["providerID"]?.string else { return nil }
    return ModelRef(id: id, providerID: provider, variant: o["variant"]?.string)
}

func parseMessages(_ raw: [JSONValue]) -> [ChatMessage] {
    var out: [ChatMessage] = []
    for v in raw {
        guard let id = v["id"]?.string, let type = v["type"]?.string else { continue }
        if ["idle", "agent-switched", "model-switched", "location-switched", "system", "synthetic", "skill"].contains(type) { continue }
        var m = ChatMessage(id: id, type: type)
        m.createdAt = v["time"]?["created"]?.double ?? 0
        switch type {
        case "user":
            m.text = v["text"]?.string ?? ""
            if let fs = v["files"]?.array {
                m.files = fs.compactMap { f in
                    let name = f["name"]?.string ?? "Файл"
                    let mime = f["mime"]?.string
                    var uri = f["uri"]?.string
                    if uri == nil, let data = f["data"]?.string, let mt = mime { uri = "data:\(mt);base64,\(data)" }
                    return FileAttachment(name: name, mime: mime, uri: uri)
                }
            }
        case "assistant":
            m.model = decodeModelRef(v["model"])
            m.agent = v["agent"]?.string
            if let blocks = v["content"]?.array {
                for b in blocks {
                    let t = b["type"]?.string ?? ""
                    if t == "text" {
                        let txt = b["text"]?.string ?? ""
                        if !txt.isEmpty { m.content.append(.text(txt)) }
                    } else if t == "reasoning" {
                        let txt = b["text"]?.string ?? ""
                        if !txt.isEmpty { m.content.append(.reasoning(txt)) }
                    } else if t == "tool" {
                        let tid = b["id"]?.string ?? UUID().uuidString
                        let name = b["name"]?.string ?? "tool"
                        let st = b["state"]
                        var info = ToolStateInfo()
                        info.status = st?["status"]?.string ?? "running"
                        info.input = st?["input"]
                        if let cont = st?["content"]?.array {
                            let texts = cont.compactMap { c -> String? in
                                if let t = c["text"]?.string { return t }
                                if c["type"]?.string == "file" { return "[файл] " + (c["name"]?.string ?? c["uri"]?.string ?? "") }
                                return nil
                            }
                            info.output = texts.joined(separator: "\n")
                        }
                        if let err = st?["error"] { info.error = err["message"]?.string ?? err["type"]?.string }
                        m.content.append(.tool(ToolCallInfo(id: tid, name: name, state: info)))
                    }
                }
            }
            if let e = v["error"] { m.error = e["message"]?.string ?? e["type"]?.string ?? "Ошибка модели" }
        case "shell":
            m.command = v["command"]?.string
            m.shellOutput = v["output"]?["output"]?.string
            m.shellStatus = v["status"]?.string
            m.exitCode = v["exit"]?.displayText
        case "compaction":
            let st = v["status"]?.string ?? ""
            m.text = st == "running" ? "Сжатие контекста…" : st == "failed" ? "Не удалось сжать контекст" : "Контекст сжат"
        default:
            break
        }
        out.append(m)
    }
    return out
}
