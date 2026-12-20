import Foundation
import SwiftUI

enum DisplayKind {
    case text(String)
    case reasoning(String, Bool)
    case tool(ToolCallInfo)
    case placeholder
}

struct DisplayItem {
    let kind: DisplayKind
}

@MainActor
final class AppModel: ObservableObject {
    // Подключение
    @Published var conn: Connection?
    @Published var serverInfo: ServerInfo?
    @Published var connecting = false
    @Published var connectError: String?
    @Published var booting = false
    @Published var online = false

    // Данные
    @Published var projects: [Project] = []
    @Published var project: Project?
    @Published var defaultDirectory: String?
    @Published var sessions: [SessionItem] = []
    @Published var activeIDs: Set<String> = []

    // Текущий чат
    @Published var sessionId: String?
    @Published var session: SessionDetail?
    @Published var messages: [ChatMessage] = []
    @Published var streaming: [String: StreamState] = [:]
    @Published var busy = false
    @Published var sending = false
    @Published var loadingMessages = false

    // Модели и агенты
    @Published var models: [ModelInfo] = []
    @Published var agents: [AgentInfo] = []
    @Published var defaultModel: ModelRef?
    @Published var lastModel: ModelRef?
    @Published var currentModel: ModelRef?
    @Published var currentAgent: String?

    // Разрешения
    @Published var pendingPermissions: [PermissionRequest] = []
    @Published var activePermission: PermissionRequest?

    // Прочее
    @Published var toast: String?
    @Published var streamTick = 0

    private var defaults: UserDefaults { UserDefaults.standard }
    private var api: APIClient?
    private var eventTask: Task<Void, Never>?
    private var healthTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var sessionsTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        if let s = defaults.string(forKey: "ocm.lastModel"), let d = s.data(using: .utf8), let ref = try? JSONDecoder().decode(ModelRef.self, from: d) {
            lastModel = ref
        }
        if let url = defaults.string(forKey: "ocm.serverURL"), let pass = Keychain.read(key: "password"), !url.isEmpty, !pass.isEmpty {
            let c = Connection(url: url, password: pass)
            self.conn = c
            self.api = APIClient(conn: c)
            self.booting = true
            Task { @MainActor [weak self] in await self?.bootstrap() }
        }
    }

    // MARK: - Подключение

    private func saveConnection(_ c: Connection) {
        defaults.set(c.url, forKey: "ocm.serverURL")
        Keychain.save(c.password, key: "password")
    }

    func connect(raw: String, password: String) async {
        let link = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        connectError = nil
        guard !link.isEmpty else { connectError = "Вставьте ссылку сопряжения или адрес сервера"; return }
        connecting = true
        defer { connecting = false }
        do {
            let c: Connection
            if link.contains("/auth/connect/") {
                c = try await APIClient.redeemPair(link)
            } else {
                let pass = password.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !pass.isEmpty else { connectError = "Введите пароль сервера"; return }
                c = Connection(url: try normalizeServerUrl(link), password: pass)
            }
            let info = try await APIClient.fetchInfo(conn: c, timeout: 120)
            saveConnection(c)
            serverInfo = info
            api = APIClient(conn: c)
            conn = c
            online = true
            booting = true
            await bootstrap()
        } catch {
            let msg: String
            if let e = error as? APIError, e.status == 401 { msg = "Неверный пароль или ссылка сопряжения устарела" } else { msg = friendlyError(error) }
            connectError = msg
        }
    }

    func disconnect(keepError: Bool = false) {
        eventTask?.cancel(); eventTask = nil
        healthTask?.cancel(); healthTask = nil
        pollTask?.cancel(); pollTask = nil
        refreshTask?.cancel(); refreshTask = nil
        sessionsTask?.cancel(); sessionsTask = nil
        api = nil
        conn = nil
        online = false
        serverInfo = nil
        booting = false
        defaults.removeObject(forKey: "ocm.serverURL")
        defaults.removeObject(forKey: "ocm.projectId")
        defaults.removeObject(forKey: "ocm.projectPath")
        defaults.removeObject(forKey: "ocm.sessionId")
        defaults.removeObject(forKey: "ocm.sessionProjectId")
        Keychain.delete(key: "password")
        projects = []; project = nil; sessions = []; activeIDs = []
        sessionId = nil; session = nil; messages = []; streaming = [:]; busy = false; sending = false; loadingMessages = false
        models = []; agents = []; defaultModel = nil; currentModel = nil; currentAgent = nil
        pendingPermissions = []; activePermission = nil
        if !keepError { connectError = nil }
    }

    private func sessionExpired() {
        disconnect(keepError: true)
        connectError = "Сессия истекла. Подключитесь заново."
    }

    // MARK: - Загрузка

    private func bootstrap() async {
        guard let api else { return }
        booting = true
        do {
            if serverInfo == nil { serverInfo = try await api.send("/api/info", timeout: 120) }
            online = true
            await loadProjects()
            var defaultDir: String?
            if let loc: LocationInfo = try? await api.send("/api/location") { defaultDir = loc.directory }
            defaultDirectory = defaultDir
            let savedId = defaults.string(forKey: "ocm.projectId")
            let savedPath = defaults.string(forKey: "ocm.projectPath")
            let savedByPath = savedPath.flatMap { sp in projects.first { normPath($0.canonical) == normPath(sp) } }
            let saved = savedByPath ?? projects.first { $0.id == savedId }
            let def = defaultDir.flatMap { d in projects.first { normPath($0.canonical) == normPath(d) } }
            project = saved ?? def ?? projects.first
            saveProject()
            await loadLocationData()
            await loadSessions()
            if let active: [String: ActiveEntry] = try? await api.data("/api/session/active") {
                activeIDs = Set(active.keys)
            }
            booting = false
            let savedSession = defaults.string(forKey: "ocm.sessionId")
            let savedForProject = defaults.string(forKey: "ocm.sessionProjectId") == project?.id
            if savedForProject, let sid = savedSession, sessions.contains(where: { $0.id == sid }) {
                await openSession(sid)
            } else {
                newChat()
            }
            startEvents()
            startHealthMonitor()
            if busy { startBusyPolling() }
        } catch {
            booting = false
            let msg = friendlyError(error)
            disconnect(keepError: true)
            connectError = msg
        }
    }

    private func saveProject() {
        defaults.set(project?.id, forKey: "ocm.projectId")
        defaults.set(project?.canonical, forKey: "ocm.projectPath")
    }

    func loadProjects() async {
        guard let api else { return }
        var arr: [Project] = (try? await api.send("/api/project")) ?? []
        arr = arr.filter { p in !p.canonical.replacingOccurrences(of: "\\", with: "/").hasSuffix("/.config/opencode") }
        if arr.isEmpty, let loc: LocationInfo = try? await api.send("/api/location") {
            arr = [Project(id: loc.project?.id ?? "default", canonical: loc.directory, name: Project.basename(loc.directory))]
        }
        projects = arr
    }

    func loadLocationData() async {
        guard let api, let project else { return }
        let q = [URLQueryItem(name: "location[directory]", value: project.canonical)]
        if let box: DataBox<[AgentInfo]> = try? await api.send(buildPath("/api/agent", q)) {
            agents = box.data.filter { !($0.hidden ?? false) && $0.mode != "subagent" }
        }
        func fetchModels() async -> ([ModelInfo], ModelRef?) {
            var ms: [ModelInfo] = []
            var def: ModelRef?
            if let box: DataBox<[ModelInfo]> = try? await api.send(buildPath("/api/model", q)) { ms = box.data }
            if let box: DataBox<ModelInfo?> = try? await api.send(buildPath("/api/model/default", q)), let d = box.data {
                def = ModelRef(id: d.id, providerID: d.providerID, variant: nil)
            }
            return (ms, def)
        }
        var (ms, def) = await fetchModels()
        var tries = 0
        while ms.isEmpty && tries < 8 {
            try? await Task.sleep(nanoseconds: 800_000_000)
            (ms, def) = await fetchModels()
            tries += 1
        }
        models = ms
        defaultModel = def
        if currentModel == nil || findModel(currentModel) == nil {
            currentModel = findModel(lastModel) != nil ? lastModel : defaultModel
        }
    }

    func loadSessions() async {
        guard let api, let project else { return }
        let q = [
            URLQueryItem(name: "directory", value: project.canonical),
            URLQueryItem(name: "limit", value: "50"),
            URLQueryItem(name: "order", value: "desc"),
            URLQueryItem(name: "archived", value: "false"),
        ]
        if let box: DataBox<[SessionItem]> = try? await api.send(buildPath("/api/session", q)) {
            sessions = box.data
            if let sid = sessionId, let s = sessions.first(where: { $0.id == sid }) {
                if session?.title != s.title { session?.title = s.title }
            }
        }
    }

    private func activateProject(_ p: Project) async {
        project = p
        saveProject()
        sessionId = nil; session = nil; messages = []; streaming = [:]; sessions = []
        models = []; agents = []; defaultModel = nil; currentModel = nil; currentAgent = nil
        pendingPermissions = []; activePermission = nil; busy = false
        defaults.removeObject(forKey: "ocm.sessionId")
        defaults.removeObject(forKey: "ocm.sessionProjectId")
        await loadLocationData()
        await loadSessions()
        newChat()
    }

    func selectProject(_ p: Project) async {
        if p.id == project?.id && normPath(p.canonical) == normPath(project?.canonical ?? "") { return }
        await activateProject(p)
    }

    func selectDirectory(_ rawPath: String) async {
        let path = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { return }
        if let known = projects.first(where: { normPath($0.canonical) == normPath(path) }) {
            await activateProject(known)
            return
        }
        let p = Project(id: "dir:" + path, canonical: path, name: Project.basename(path))
        if !projects.contains(where: { $0.id == p.id }) { projects.append(p) }
        await activateProject(p)
    }

    // MARK: - Папки на сервере

    func listFolders(_ dir: String) async throws -> [FSEntry] {
        guard let api else { throw APIError(message: "Нет подключения к серверу", status: 0) }
        let q = [URLQueryItem(name: "location[directory]", value: dir)]
        let box: DataBox<[FSEntry]> = try await api.send(buildPath("/api/fs/list", q))
        return box.data
            .filter { $0.isDirectory && !$0.name.isEmpty && $0.name != "." && $0.name != ".." }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func createFolder(in parent: String, name rawName: String) async throws -> String {
        guard let api else { throw APIError(message: "Нет подключения к серверу", status: 0) }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw APIError(message: "Введите имя папки", status: 0) }
        guard name != ".", name != "..", !name.contains("/"), !name.contains("\\") else {
            throw APIError(message: "Недопустимое имя папки", status: 0)
        }
        let target = joinPath(parent, name)
        struct ShellBody: Encodable { let command: String }
        struct ShellCreated: Decodable { let id: String }
        let q = [URLQueryItem(name: "location[directory]", value: parent)]
        let _: DataBox<ShellCreated> = try await api.send(
            buildPath("/api/shell", q),
            method: "POST",
            bodyData: try JSONEncoder().encode(ShellBody(command: "mkdir -p -- " + shellQuote(target)))
        )
        for _ in 0..<6 {
            try? await Task.sleep(nanoseconds: 300_000_000)
            if let items = try? await listFolders(parent), items.contains(where: { $0.name == name }) {
                return target
            }
        }
        throw APIError(message: "Не удалось создать папку. Проверьте права доступа.", status: 0)
    }

    func checkHealth() async {
        guard let api, conn != nil else { return }
        do {
            let info: ServerInfo = try await api.send("/api/info", timeout: 12)
            serverInfo = info
            if !online { online = true }
        } catch {
            if let e = error as? APIError {
                if e.status == 401 { sessionExpired(); return }
                if e.status == 0 { online = false }
            } else {
                online = false
            }
        }
    }

    func checkConnection() async {
        guard let api else { return }
        do {
            let info: ServerInfo = try await api.send("/api/info", timeout: 120)
            serverInfo = info
            online = true
            showToast("Связь есть · OpenCode \(info.version ?? "")")
        } catch {
            if let e = error as? APIError, e.status == 0 { online = false }
            showToast(friendlyError(error))
        }
    }

    private func startHealthMonitor() {
        healthTask?.cancel()
        healthTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                let delay: UInt64 = self.online ? 10_000_000_000 : 4_000_000_000
                try? await Task.sleep(nanoseconds: delay)
                if Task.isCancelled { break }
                await self.checkHealth()
            }
        }
    }

    func appBecameActive() {
        startEvents()
        startHealthMonitor()
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.checkHealth()
            guard self.online else { return }
            await self.loadSessions()
            if let sid = self.sessionId {
                if let active: [String: ActiveEntry] = try? await self.api?.data("/api/session/active") {
                    self.activeIDs = Set(active.keys)
                    self.busy = active[sid] != nil
                }
                await self.refreshMessages()
                await self.refreshSessionMeta()
                if self.busy { self.startBusyPolling() }
            }
        }
    }

    private func startBusyPolling() {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                guard let self, !Task.isCancelled, let sid = self.sessionId, self.busy else { break }
                await self.refreshMessages()
                if let active: [String: ActiveEntry] = try? await self.api?.data("/api/session/active") {
                    self.activeIDs = Set(active.keys)
                    if active[sid] == nil {
                        let hasAssistant = self.messages.contains { $0.isAssistant && !$0.id.hasPrefix("local_") }
                        if hasAssistant {
                            self.busy = false
                            self.finalizeExecution()
                            break
                        }
                    }
                }
            }
        }
    }

    // MARK: - Сессии

    func openSession(_ id: String) async {
        guard let api else { return }
        sessionId = id
        pendingPermissions = []; activePermission = nil
        messages = []; streaming = [:]; loadingMessages = true; busy = false
        defaults.set(id, forKey: "ocm.sessionId")
        defaults.set(project?.id, forKey: "ocm.sessionProjectId")
        do {
            let s: SessionDetail = try await api.data("/api/session/\(id)")
            let q = [URLQueryItem(name: "order", value: "asc"), URLQueryItem(name: "limit", value: "100")]
            let raw: [JSONValue] = try await api.data(buildPath("/api/session/\(id)/message", q))
            let perms: [PermissionRequest] = (try? await api.data("/api/session/\(id)/permission")) ?? []
            let active: [String: ActiveEntry] = (try? await api.data("/api/session/active")) ?? [:]
            guard sessionId == id else { return }
            session = s
            messages = parseMessages(raw)
            pendingPermissions = perms
            if !active.isEmpty { activeIDs = Set(active.keys) }
            busy = active[id] != nil
            currentAgent = s.agent
            if let m = s.model, findModel(m) != nil { currentModel = m } else { currentModel = defaultModel }
            loadingMessages = false
            if busy { startBusyPolling() }
            if let p = pendingPermissions.first, activePermission == nil { activePermission = p }
        } catch {
            guard sessionId == id else { return }
            loadingMessages = false
            if let e = error as? APIError, e.status == 404 {
                showToast("Сессия не найдена")
                newChat()
            } else {
                showToast(friendlyError(error))
            }
        }
    }

    func newChat() {
        pollTask?.cancel(); pollTask = nil
        refreshTask?.cancel(); refreshTask = nil
        sessionId = nil; session = nil; messages = []; streaming = [:]; busy = false; loadingMessages = false
        pendingPermissions = []; activePermission = nil
        currentAgent = nil
        currentModel = findModel(lastModel) != nil ? lastModel : defaultModel
        defaults.removeObject(forKey: "ocm.sessionId")
        saveProject()
    }

    func deleteSession(_ id: String) async {
        guard let api else { return }
        do {
            let _: EmptyResponse = try await api.send("/api/session/\(id)", method: "DELETE")
            sessions.removeAll { $0.id == id }
            if sessionId == id { newChat() }
            showToast("Сессия удалена")
        } catch { showToast(friendlyError(error)) }
    }

    // MARK: - Отправка

    func send(text raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending, let api, let project else { return }
        sending = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.sending = false }
            var sid = self.sessionId
            let wasBusy = self.busy
            do {
                if sid == nil {
                    struct CreateBody: Encodable {
                        let location: LocationRef
                        let title: String?
                        let model: ModelRef?
                        let agent: String?
                    }
                    let body = CreateBody(
                        location: LocationRef(directory: project.canonical),
                        title: String(text.replacingOccurrences(of: "\n", with: " ").prefix(80)),
                        model: self.currentModel ?? self.defaultModel,
                        agent: self.currentAgent
                    )
                    let created: SessionDetail = try await api.data("/api/session", method: "POST", bodyData: try JSONEncoder().encode(body))
                    sid = created.id
                    self.sessionId = created.id
                    self.session = created
                    self.loadingMessages = false
                    if let a = created.agent { self.currentAgent = a }
                    if let m = created.model { self.currentModel = m }
                    self.defaults.set(created.id, forKey: "ocm.sessionId")
                    self.defaults.set(project.id, forKey: "ocm.sessionProjectId")
                }
                guard let sid else { return }
                let localId = "local_\(Int(Date().timeIntervalSince1970 * 1000))"
                if sid == self.sessionId {
                    var local = ChatMessage(id: localId, type: "user")
                    local.text = text
                    local.createdAt = Date().timeIntervalSince1970 * 1000
                    self.messages.append(local)
                    self.busy = true
                    self.streamTick += 1
                }
                struct PromptBody: Encodable { let text: String }
                let _: EmptyResponse = try await api.send("/api/session/\(sid)/prompt", method: "POST", bodyData: try JSONEncoder().encode(PromptBody(text: text)))
                if sid == self.sessionId {
                    self.busy = true
                    self.online = true
                    self.activeIDs.insert(sid)
                    self.scheduleRefresh(0.15)
                    self.startBusyPolling()
                }
                await self.loadSessions()
            } catch {
                if sid == self.sessionId {
                    self.messages.removeAll { $0.id.hasPrefix("local_") }
                    self.busy = wasBusy
                    if let e = error as? APIError, e.status == 401 { self.sessionExpired(); return }
                    self.showToast(friendlyError(error))
                }
            }
        }
    }

    func interrupt() {
        guard let api, let sid = sessionId else { return }
        Task { @MainActor [weak self] in
            do {
                let _: EmptyResponse = try await api.send("/api/session/\(sid)/interrupt", method: "POST")
            } catch {
                if let e = error as? APIError, e.status == 401 { self?.sessionExpired(); return }
                self?.showToast(friendlyError(error))
            }
        }
    }

    // MARK: - Модели и агенты

    func findModel(_ ref: ModelRef?) -> ModelInfo? {
        guard let ref else { return nil }
        return models.first { $0.matches(ref) }
    }

    func modelName(_ ref: ModelRef?) -> String {
        guard let ref else { return "Модель" }
        let m = findModel(ref)
        let base = m?.displayName ?? ref.id
        if let v = ref.variant, v != "default" { return "\(base) · \(v)" }
        return base
    }

    func modelSubtitle(_ m: ModelInfo) -> String {
        var parts = [m.providerID]
        if let ctx = m.limit?.context { parts.append("\(ctx / 1000)K контекст") }
        return parts.joined(separator: " · ")
    }

    func agentName(_ id: String?) -> String {
        if let id, let a = agents.first(where: { $0.id == id }) { return a.name ?? id }
        return agents.first?.name ?? "Агент"
    }

    func selectModel(_ ref: ModelRef) {
        currentModel = ref
        lastModel = ref
        if let d = try? JSONEncoder().encode(ref) { defaults.set(String(data: d, encoding: .utf8), forKey: "ocm.lastModel") }
        guard let api, let sid = sessionId else { return }
        Task { @MainActor [weak self] in
            struct Body: Encodable { let model: ModelRef }
            do {
                let _: EmptyResponse = try await api.send("/api/session/\(sid)/model", method: "POST", bodyData: try JSONEncoder().encode(Body(model: ref)))
                self?.showToast("Модель: " + (self?.modelName(ref) ?? ""))
            } catch {
                if let e = error as? APIError, e.status == 401 { self?.sessionExpired(); return }
                self?.showToast(friendlyError(error))
            }
        }
    }

    func selectAgent(_ id: String) {
        currentAgent = id
        if session?.id == sessionId { session?.agent = id }
        guard let api, let sid = sessionId else { return }
        Task { @MainActor [weak self] in
            struct Body: Encodable { let agent: String }
            do {
                let _: EmptyResponse = try await api.send("/api/session/\(sid)/agent", method: "POST", bodyData: try JSONEncoder().encode(Body(agent: id)))
            } catch {
                if let e = error as? APIError, e.status == 401 { self?.sessionExpired(); return }
                self?.showToast(friendlyError(error))
            }
        }
    }

    // MARK: - Разрешения

    func replyPermission(_ p: PermissionRequest, decision: String) {
        guard let api else { return }
        Task { @MainActor [weak self] in
            struct Body: Encodable { let decision: String }
            do {
                let _: EmptyResponse = try await api.send("/api/session/\(p.sessionID)/permission/\(p.id)/reply", method: "POST", bodyData: try JSONEncoder().encode(Body(decision: decision)))
                self?.pendingPermissions.removeAll { $0.id == p.id }
                self?.activePermission = nil
                self?.showToast(decision == "reject" ? "Отклонено" : "Разрешено")
                try? await Task.sleep(nanoseconds: 350_000_000)
                self?.presentNextPermission()
            } catch {
                if let e = error as? APIError, e.status == 401 { self?.sessionExpired(); return }
                self?.showToast(friendlyError(error))
            }
        }
    }

    func presentNextPermission() {
        if activePermission == nil, let p = pendingPermissions.first { activePermission = p }
    }

    // MARK: - События SSE

    private func startEvents() {
        eventTask?.cancel()
        eventTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, let api = self.api else { break }
                var connected = false
                do {
                    let stream = api.openEventStream()
                    for try await ev in stream {
                        if Task.isCancelled { break }
                        if ev.type == "server.connected" {
                            if !connected { connected = true; self.handleUp() }
                        }
                        self.handle(ev)
                    }
                } catch {}
                if Task.isCancelled { break }
                self.handleDown()
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
    }

    private func handleUp() {
        online = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.loadSessions()
            guard let api = self.api, let sid = self.sessionId else { return }
            if let active: [String: ActiveEntry] = try? await api.data("/api/session/active") {
                self.activeIDs = Set(active.keys)
                self.busy = active[sid] != nil
                if !self.busy { self.streaming = [:] }
            }
            await self.refreshMessages()
            await self.refreshSessionMeta()
            if self.busy { self.startBusyPolling() }
        }
    }

    private func handleDown() {
        // Разрыв SSE ещё не значит, что сервер недоступен: проверяем здоровье отдельным запросом.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.checkHealth()
        }
    }

    private func handle(_ ev: SSEEvent) {
        let type = ev.type
        let d = ev.data ?? .null
        guard type != "server.connected" else { return }

        switch type {
        case "permission.asked":
            if let obj = d.object,
               let data = try? JSONSerialization.data(withJSONObject: obj.mapValues { $0.jsonObject }),
               let p = try? JSONDecoder().decode(PermissionRequest.self, from: data),
               p.sessionID == sessionId {
                if !pendingPermissions.contains(where: { $0.id == p.id }) { pendingPermissions.append(p) }
                if activePermission == nil { activePermission = p }
            }
            return
        case "permission.replied":
            if let rid = d["requestID"]?.string {
                pendingPermissions.removeAll { $0.id == rid }
                if activePermission?.id == rid {
                    activePermission = nil
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        self?.presentNextPermission()
                    }
                }
            }
            return
        case "session.renamed":
            if let sid = d["sessionID"]?.string, let title = d["title"]?.string {
                if let i = sessions.firstIndex(where: { $0.id == sid }) { sessions[i].title = title }
                if session?.id == sid { session?.title = title }
            }
            return
        case "session.created", "session.deleted", "session.archived", "session.unarchived":
            scheduleSessions()
            if type == "session.deleted", let sid = d["sessionID"]?.string, sid == sessionId {
                showToast("Сессия удалена")
                newChat()
            }
            return
        case "session.model.selected":
            if let sid = d["sessionID"]?.string, let m = decodeModelRef(d["model"]) {
                if let i = sessions.firstIndex(where: { $0.id == sid }) { sessions[i].model = m }
                if session?.id == sid { session?.model = m }
                if sessionId == sid { currentModel = m }
            }
            return
        case "session.agent.selected":
            if let sid = d["sessionID"]?.string, let a = d["agent"]?.string {
                if let i = sessions.firstIndex(where: { $0.id == sid }) { sessions[i].agent = a }
                if session?.id == sid { session?.agent = a }
                if sessionId == sid { currentAgent = a }
            }
            return
        case "session.forked", "session.moved":
            scheduleSessions()
            return
        default:
            break
        }

        guard let sid = d["sessionID"]?.string else { return }

        switch type {
        case "session.execution.started":
            activeIDs.insert(sid)
            if sid == sessionId {
                busy = true
                scheduleRefresh(0.12)
                startBusyPolling()
            }
        case "session.execution.succeeded", "session.execution.failed", "session.execution.interrupted":
            activeIDs.remove(sid)
            guard sid == sessionId else { return }
            busy = false
            if type == "session.execution.failed" {
                let msg = d["error"]?["message"]?.string ?? d["error"]?["type"]?.string ?? "выполнение прервано"
                showToast("Ошибка: " + msg)
            }
            finalizeExecution()
        case "session.step.started":
            guard sid == sessionId else { return }
            activeIDs.insert(sid)
            busy = true
            if let mid = d["assistantMessageID"]?.string, !mid.isEmpty {
                ensureAssistant(mid, model: decodeModelRef(d["model"]), agent: d["agent"]?.string)
            }
        case "session.reasoning.started":
            guard sid == sessionId, let mid = d["assistantMessageID"]?.string else { return }
            ensureAssistant(mid, model: nil, agent: nil)
            ensureBlock(mid, type: "reasoning", ordinal: d["ordinal"]?.int ?? 0)
        case "session.reasoning.delta":
            guard sid == sessionId, let mid = d["assistantMessageID"]?.string else { return }
            ensureAssistant(mid, model: nil, agent: nil)
            appendBlock(mid, type: "reasoning", ordinal: d["ordinal"]?.int ?? 0, delta: d["delta"]?.string ?? "")
        case "session.reasoning.ended":
            guard sid == sessionId, let mid = d["assistantMessageID"]?.string else { return }
            ensureAssistant(mid, model: nil, agent: nil)
            finishBlock(mid, type: "reasoning", ordinal: d["ordinal"]?.int ?? 0, text: d["text"]?.string)
        case "session.text.started":
            guard sid == sessionId, let mid = d["assistantMessageID"]?.string else { return }
            ensureAssistant(mid, model: nil, agent: nil)
            ensureBlock(mid, type: "text", ordinal: d["ordinal"]?.int ?? 0)
        case "session.text.delta":
            guard sid == sessionId, let mid = d["assistantMessageID"]?.string else { return }
            ensureAssistant(mid, model: nil, agent: nil)
            appendBlock(mid, type: "text", ordinal: d["ordinal"]?.int ?? 0, delta: d["delta"]?.string ?? "")
        case "session.text.ended":
            guard sid == sessionId, let mid = d["assistantMessageID"]?.string else { return }
            ensureAssistant(mid, model: nil, agent: nil)
            finishBlock(mid, type: "text", ordinal: d["ordinal"]?.int ?? 0, text: d["text"]?.string)
        case "session.tool.input.started", "session.tool.called", "session.tool.success", "session.tool.failed", "session.tool.progress", "session.tool.durable":
            guard sid == sessionId else { return }
            activeIDs.insert(sid)
            busy = true
            if let mid = d["assistantMessageID"]?.string, !mid.isEmpty {
                ensureAssistant(mid, model: nil, agent: nil)
            }
            scheduleRefresh(0.22)
        case "session.step.ended", "session.step.failed", "session.step.streamed", "session.message.content.updated":
            guard sid == sessionId else { return }
            scheduleRefresh(0.22)
        case "session.inbox.enqueued", "session.inbox.delivered":
            guard sid == sessionId else { return }
            scheduleRefresh(0.08)
        case "session.idle":
            guard sid == sessionId else { return }
            busy = false
            finalizeExecution()
        default:
            break
        }
    }

    // MARK: - Стриминг и обновления

    private func ensureAssistant(_ id: String, model: ModelRef?, agent: String?) {
        var st = streaming[id] ?? StreamState()
        if let m = model { st.model = m }
        if let a = agent { st.agent = a }
        streaming[id] = st
        if !messages.contains(where: { $0.id == id }) {
            var m = ChatMessage(id: id, type: "assistant")
            m.createdAt = Date().timeIntervalSince1970 * 1000
            messages.append(m)
        }
        streamTick += 1
    }

    private func ensureBlock(_ id: String, type: String, ordinal: Int) {
        var st = streaming[id] ?? StreamState()
        if !st.blocks.contains(where: { $0.type == type && $0.ordinal == ordinal }) {
            st.blocks.append(StreamBlock(type: type, ordinal: ordinal, text: "", done: false))
        }
        streaming[id] = st
        streamTick += 1
    }

    private func appendBlock(_ id: String, type: String, ordinal: Int, delta: String) {
        var st = streaming[id] ?? StreamState()
        if let i = st.blocks.firstIndex(where: { $0.type == type && $0.ordinal == ordinal }) {
            st.blocks[i].text += delta
        } else {
            st.blocks.append(StreamBlock(type: type, ordinal: ordinal, text: delta, done: false))
        }
        streaming[id] = st
        streamTick += 1
    }

    private func finishBlock(_ id: String, type: String, ordinal: Int, text: String?) {
        var st = streaming[id] ?? StreamState()
        if let i = st.blocks.firstIndex(where: { $0.type == type && $0.ordinal == ordinal }) {
            if let text { st.blocks[i].text = text }
            st.blocks[i].done = true
        } else {
            st.blocks.append(StreamBlock(type: type, ordinal: ordinal, text: text ?? "", done: true))
        }
        streaming[id] = st
        streamTick += 1
    }

    func scheduleRefresh(_ delay: Double) {
        refreshTask?.cancel()
        guard sessionId != nil else { return }
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            await self.refreshMessages()
        }
    }

    private func scheduleSessions() {
        sessionsTask?.cancel()
        sessionsTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.loadSessions()
        }
    }

    private func finalizeExecution() {
        pollTask?.cancel(); pollTask = nil
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard let self, !Task.isCancelled else { return }
            await self.refreshMessages()
            self.streaming = [:]
            self.streamTick += 1
            await self.refreshSessionMeta()
            await self.loadSessions()
            self.busy = false
        }
    }

    private func refreshMessages() async {
        guard let api, let sid = sessionId else { return }
        let q = [URLQueryItem(name: "order", value: "asc"), URLQueryItem(name: "limit", value: "100")]
        guard let raw: [JSONValue] = try? await api.data(buildPath("/api/session/\(sid)/message", q)), sid == sessionId else { return }
        let loaded = parseMessages(raw)
        let serverUserTexts = loaded.filter { $0.isUser }.compactMap { $0.text }
        let keptLocals = messages.filter { $0.id.hasPrefix("local_") && !serverUserTexts.contains($0.text ?? "") }
        messages = loaded + keptLocals
        streamTick += 1
    }

    private func refreshSessionMeta() async {
        guard let api, let sid = sessionId else { return }
        if let s: SessionDetail = try? await api.data("/api/session/\(sid)"), sid == sessionId {
            session = s
            if let i = sessions.firstIndex(where: { $0.id == sid }) {
                sessions[i].title = s.title
                sessions[i].model = s.model
                sessions[i].agent = s.agent
                sessions[i].time = s.time
            }
            if let a = s.agent { currentAgent = a }
            if let m = s.model, findModel(m) != nil { currentModel = m }
        }
        if let perms: [PermissionRequest] = try? await api.data("/api/session/\(sid)/permission"), sid == sessionId {
            pendingPermissions = perms
            if activePermission == nil, let p = perms.first { activePermission = p }
        }
    }

    // MARK: - Отображение сообщений

    func displayItems(for msg: ChatMessage) -> [DisplayItem] {
        guard msg.isAssistant else { return [] }
        let st = streaming[msg.id]
        var items: [DisplayItem] = []
        var usedText = 0
        var usedReason = 0
        for block in msg.content {
            switch block {
            case .text(let t):
                let ord = usedText
                usedText += 1
                if let sb = st?.blocks.first(where: { $0.type == "text" && $0.ordinal == ord }) {
                    items.append(DisplayItem(kind: .text(sb.text.count >= t.count ? sb.text : t)))
                } else {
                    items.append(DisplayItem(kind: .text(t)))
                }
            case .reasoning(let t):
                let ord = usedReason
                usedReason += 1
                if let sb = st?.blocks.first(where: { $0.type == "reasoning" && $0.ordinal == ord }) {
                    items.append(DisplayItem(kind: .reasoning(sb.text.count >= t.count ? sb.text : t, !sb.done)))
                } else {
                    items.append(DisplayItem(kind: .reasoning(t, false)))
                }
            case .tool(let tool):
                items.append(DisplayItem(kind: .tool(tool)))
            }
        }
        if let st {
            for sb in st.blocks {
                let covered = sb.type == "text" ? sb.ordinal < usedText : sb.ordinal < usedReason
                if covered { continue }
                if sb.type == "text" {
                    if !sb.text.isEmpty { items.append(DisplayItem(kind: .text(sb.text))) }
                } else if sb.type == "reasoning" {
                    if !sb.text.isEmpty { items.append(DisplayItem(kind: .reasoning(sb.text, !sb.done))) }
                }
            }
        }
        if items.isEmpty { items.append(DisplayItem(kind: .placeholder)) }
        return items
    }

    func isStreaming(_ msg: ChatMessage) -> Bool {
        streaming[msg.id] != nil
    }

    // MARK: - Тост

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }
}
