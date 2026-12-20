import Foundation

func buildPath(_ path: String, _ query: [URLQueryItem] = []) -> String {
    if query.isEmpty { return path }
    var comps = URLComponents()
    comps.path = path
    comps.queryItems = query
    return comps.string ?? path
}

func withScheme(_ raw: String) -> String {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.range(of: "^[a-zA-Z][a-zA-Z0-9+.-]*://", options: .regularExpression) != nil { return s }
    let local = s.range(of: "^(localhost|127\\.|192\\.168\\.|10\\.|172\\.(1[6-9]|2\\d|3[01])\\.|0\\.0\\.0\\.0)", options: .regularExpression) != nil
        || s.range(of: "^[\\w.-]+:\\d+(/|$)", options: .regularExpression) != nil
    return (local ? "http://" : "https://") + s
}

func normalizeServerUrl(_ raw: String) throws -> String {
    guard let u = URLComponents(string: withScheme(raw)), let scheme = u.scheme, let host = u.host, scheme == "http" || scheme == "https" else {
        throw APIError(message: "Некорректный адрес сервера", status: 0)
    }
    var out = "\(scheme)://\(host)"
    if let port = u.port { out += ":\(port)" }
    let path = (u.path).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    if !path.isEmpty { out += "/" + path }
    return out
}

final class APIClient {
    let conn: Connection
    private let session: URLSession
    private let baseURL: URL

    init(conn: Connection) {
        self.conn = conn
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 3600
        cfg.timeoutIntervalForResource = 0
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: cfg)
        self.baseURL = URL(string: conn.url) ?? URL(string: "http://127.0.0.1")!
    }

    private var authHeader: String {
        "Basic " + Data(("opencode:" + conn.password).utf8).base64EncodedString()
    }

    private func makeRequest(_ path: String, method: String, bodyData: Data?, timeout: TimeInterval) -> URLRequest {
        let url = URL(string: path, relativeTo: baseURL)?.absoluteURL ?? baseURL
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue(authHeader, forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bodyData {
            req.httpBody = bodyData
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return req
    }

    func send<T: Decodable>(_ path: String, method: String = "GET", bodyData: Data? = nil, timeout: TimeInterval = 60) async throws -> T {
        let req = makeRequest(path, method: method, bodyData: bodyData, timeout: timeout)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch let e as URLError {
            if e.code == .timedOut { throw APIError(message: "Сервер не отвечает. Если он спит, подождите полминуты и попробуйте снова.", status: 0) }
            throw APIError(message: "Сервер недоступен. Проверьте соединение.", status: 0)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError(message: "Некорректный ответ сервера", status: 0) }
        if !(200..<300).contains(http.statusCode) {
            var msg = "Ошибка сервера (\(http.statusCode))"
            if let v = try? JSONDecoder().decode(JSONValue.self, from: data) {
                if let m = v["message"]?.string ?? v["error"]?["message"]?.string, !m.isEmpty { msg = m }
                else if let t = v["_tag"]?.string { msg = t }
            }
            throw APIError(message: msg, status: http.statusCode)
        }
        if T.self == EmptyResponse.self, let empty = EmptyResponse() as? T { return empty }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError(message: "Не удалось разобрать ответ сервера", status: http.statusCode)
        }
    }

    func data<T: Decodable>(_ path: String, method: String = "GET", bodyData: Data? = nil, timeout: TimeInterval = 60) async throws -> T {
        let box: DataBox<T> = try await send(path, method: method, bodyData: bodyData, timeout: timeout)
        return box.data
    }

    func openEventStream() -> AsyncThrowingStream<SSEEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let req = makeRequest("/api/event", method: "GET", bodyData: nil, timeout: 3600)
                var streamReq = req
                streamReq.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                do {
                    let (bytes, response) = try await session.bytes(for: streamReq)
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        throw APIError(message: "Поток событий недоступен", status: (response as? HTTPURLResponse)?.statusCode ?? 0)
                    }
                    // Читаем поток побайтово, чтобы не зависеть от того, как AsyncLineSequence обрабатывает пустые строки.
                    var lineBytes: [UInt8] = []
                    var dataLines: [String] = []
                    func dispatch() {
                        guard !dataLines.isEmpty else { return }
                        let payload = dataLines.joined(separator: "\n")
                        dataLines.removeAll(keepingCapacity: true)
                        if let d = payload.data(using: .utf8), let ev = try? JSONDecoder().decode(SSEEvent.self, from: d) {
                            continuation.yield(ev)
                        }
                    }
                    for try await byte in bytes {
                        if Task.isCancelled { break }
                        if byte == 10 {
                            let line = String(decoding: lineBytes, as: UTF8.self)
                            lineBytes.removeAll(keepingCapacity: true)
                            if line.isEmpty {
                                dispatch()
                            } else if line.hasPrefix("data:") {
                                var value = String(line.dropFirst(5))
                                if value.hasPrefix(" ") { value.removeFirst() }
                                dataLines.append(value)
                            }
                        } else if byte != 13 {
                            lineBytes.append(byte)
                        }
                    }
                    dispatch()
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func fetchInfo(conn: Connection, timeout: TimeInterval = 120) async throws -> ServerInfo {
        let client = APIClient(conn: conn)
        return try await client.send("/api/info", timeout: timeout)
    }

    static func redeemPair(_ raw: String) async throws -> Connection {
        let s = withScheme(raw)
        guard let u = URLComponents(string: s), let scheme = u.scheme, let host = u.host else {
            throw APIError(message: "Это не ссылка сопряжения", status: 0)
        }
        let parts = u.path.split(separator: "/").map(String.init)
        guard let idx = parts.firstIndex(of: "connect"), idx > 0, parts[idx - 1] == "auth", idx + 1 < parts.count else {
            throw APIError(message: "В ссылке нет кода сопряжения. Нужна ссылка вида …/auth/connect/КОД", status: 0)
        }
        let code = parts[idx + 1]
        var base = "\(scheme)://\(host)"
        if let port = u.port { base += ":\(port)" }
        guard let url = URL(string: base + "/auth/connect/" + code) else {
            throw APIError(message: "Некорректная ссылка сопряжения", status: 0)
        }
        var req = URLRequest(url: url)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 60
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError(message: "Сервер недоступен. Проверьте интернет и адрес.", status: 0)
        }
        let http = response as? HTTPURLResponse
        let value = try? JSONDecoder().decode(JSONValue.self, from: data)
        if http?.statusCode ?? 0 >= 300 || value?["token"]?.string == nil {
            let msg = value?["message"]?.string ?? "Ссылка сопряжения истекла или уже использована. Получите новую командой opencode pair."
            throw APIError(message: msg, status: http?.statusCode ?? 0)
        }
        return Connection(url: base, password: value!["token"]!.string!)
    }
}
