import Foundation
import Observation

enum BlogAPIError: LocalizedError, Equatable {
    case invalidServerURL
    case unauthorized(String)
    case serverError(Int, String)
    case decodingFailed(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidServerURL:
            return "服务器地址格式不正确"
        case let .unauthorized(msg):
            return msg.isEmpty ? "管理员会话已过期，请重新登录" : msg
        case let .serverError(_, msg):
            return msg.isEmpty ? "服务器返回异常" : msg
        case let .decodingFailed(msg):
            return "数据解析失败：\(msg)"
        case let .network(msg):
            return "网络连接异常：\(msg)"
        }
    }
}

private final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate {
    private let handler: @Sendable (Double) -> Void

    init(handler: @escaping @Sendable (Double) -> Void) {
        self.handler = handler
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        guard totalBytesExpectedToSend > 0 else { return }
        let fraction = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
        handler(min(max(fraction, 0.0), 1.0))
    }
}

/// Complete, zero-dependency URLSession client matching shorthair blog backend v2.1.1.
@MainActor
@Observable
final class BlogAPIClient {
    static let defaultBaseURL = "https://home.shorthair.dpdns.org:8443"

    var baseURLString: String {
        didSet {
            UserDefaults.standard.set(baseURLString, forKey: "shorthair.server.baseURL")
        }
    }

    var autoReloginEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoReloginEnabled, forKey: "shorthair.auth.autoRelogin")
        }
    }

    private(set) var adminCookieValue: String?
    private let session: URLSession
    private let decoder = JSONDecoder()

    init() {
        let savedURL = UserDefaults.standard.string(forKey: "shorthair.server.baseURL")
        self.baseURLString = (savedURL?.isEmpty == false) ? savedURL! : Self.defaultBaseURL
        if UserDefaults.standard.object(forKey: "shorthair.auth.autoRelogin") == nil {
            self.autoReloginEnabled = true
        } else {
            self.autoReloginEnabled = UserDefaults.standard.bool(forKey: "shorthair.auth.autoRelogin")
        }
        self.adminCookieValue = KeychainStore.load(.adminCookie)

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 300
        config.httpShouldSetCookies = false // Deterministic cookie header injection from Keychain
        config.httpCookieAcceptPolicy = .never
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    var normalizedBaseURL: URL? {
        var trimmed = baseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        if !trimmed.contains("://") {
            trimmed = "https://" + trimmed
        }
        return URL(string: trimmed)
    }

    func resolveURL(_ raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return URL(string: trimmed)
        }
        guard let base = normalizedBaseURL else { return nil }
        let path = trimmed.hasPrefix("/") ? trimmed : "/" + trimmed
        return URL(string: path, relativeTo: base)?.absoluteURL
    }

    func coverURL(forSongId id: String) -> URL? {
        resolveURL("/api/music/cover?id=\(id)")
    }

    func streamURL(forSongId id: String) -> URL? {
        resolveURL("/api/music/stream?id=\(id)")
    }

    // MARK: - Core Request Engine

    private func makeRequest(
        path: String,
        method: String = "GET",
        jsonBody: [String: Any]? = nil,
        timeout: TimeInterval = 20
    ) throws -> URLRequest {
        guard let url = resolveURL(path) else {
            throw BlogAPIError.invalidServerURL
        }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Shorthair-iOS/1.0", forHTTPHeaderField: "User-Agent")
        if let cookie = adminCookieValue, !cookie.isEmpty {
            req.setValue("blog_admin=\(cookie)", forHTTPHeaderField: "Cookie")
        }
        if let jsonBody {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: jsonBody, options: [])
        }
        return req
    }

    private func captureAdminCookie(from response: HTTPURLResponse, url: URL) {
        var stringHeaders: [String: String] = [:]
        for (k, v) in response.allHeaderFields {
            if let ks = k as? String, let vs = v as? String {
                stringHeaders[ks] = vs
            }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: stringHeaders, for: url)
        if let adminCookie = cookies.first(where: { $0.name == "blog_admin" }), !adminCookie.value.isEmpty {
            adminCookieValue = adminCookie.value
            KeychainStore.save(adminCookie.value, for: .adminCookie)
        }
    }

    private func performRaw(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, resp) = try await session.data(for: request)
            guard let http = resp as? HTTPURLResponse else {
                throw BlogAPIError.network("无效的响应")
            }
            return (data, http)
        } catch let err as BlogAPIError {
            throw err
        } catch {
            throw BlogAPIError.network(error.localizedDescription)
        }
    }

    private func requestJSON<T: Decodable>(
        path: String,
        method: String = "GET",
        jsonBody: [String: Any]? = nil,
        allowReloginRetry: Bool = true
    ) async throws -> T {
        let req = try makeRequest(path: path, method: method, jsonBody: jsonBody)
        let (data, http) = try await performRaw(req)

        if http.statusCode == 401 {
            if allowReloginRetry, autoReloginEnabled, let savedPassword = KeychainStore.load(.adminPassword), !savedPassword.isEmpty {
                do {
                    try await login(password: savedPassword, rememberPassword: true)
                    return try await requestJSON(path: path, method: method, jsonBody: jsonBody, allowReloginRetry: false)
                } catch {
                    // Fall through to report 401
                }
            }
            let errObj = try? decoder.decode(BasicResponse.self, from: data)
            throw BlogAPIError.unauthorized(errObj?.error ?? "需要管理员登录")
        }

        if http.statusCode < 200 || http.statusCode >= 300 {
            let errObj = try? decoder.decode(BasicResponse.self, from: data)
            throw BlogAPIError.serverError(http.statusCode, errObj?.error ?? "HTTP \(http.statusCode)")
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw BlogAPIError.decodingFailed(error.localizedDescription)
        }
    }

    // MARK: - Auth

    func login(password: String, rememberPassword: Bool) async throws {
        let req = try makeRequest(path: "/api/admin/login", method: "POST", jsonBody: ["password": password])
        let (data, http) = try await performRaw(req)

        guard http.statusCode == 200 else {
            let errObj = try? decoder.decode(BasicResponse.self, from: data)
            let msg = errObj?.error ?? "登录失败 (HTTP \(http.statusCode))"
            if http.statusCode == 401 {
                throw BlogAPIError.unauthorized(msg)
            }
            throw BlogAPIError.serverError(http.statusCode, msg)
        }

        if let url = req.url {
            captureAdminCookie(from: http, url: url)
        }

        if rememberPassword {
            KeychainStore.save(password, for: .adminPassword)
        } else {
            KeychainStore.delete(.adminPassword)
        }
    }

    func pingAdmin() async -> Bool {
        guard adminCookieValue != nil || (autoReloginEnabled && KeychainStore.load(.adminPassword) != nil) else {
            return false
        }
        do {
            let res: BasicResponse = try await requestJSON(path: "/api/admin/ping")
            return res.ok == true
        } catch {
            return false
        }
    }

    func logout() async {
        _ = try? await requestJSON(path: "/api/admin/logout", method: "POST", allowReloginRetry: false) as BasicResponse
        adminCookieValue = nil
        KeychainStore.clearAll()
    }

    // MARK: - Site & Dashboard

    func fetchSiteSettings() async throws -> SiteSettings {
        let res: SiteSettingsResponse = try await requestJSON(path: "/api/site", allowReloginRetry: false)
        return res.settings ?? .default
    }

    func updateSiteSettings(_ patch: [String: Any]) async throws -> SiteSettings {
        let res: DataValueResponse<SiteSettings> = try await requestJSON(
            path: "/api/admin/data/site",
            method: "PUT",
            jsonBody: ["value": patch]
        )
        return res.value ?? .default
    }

    func fetchVisitStats() async throws -> VisitStatsResponse {
        try await requestJSON(path: "/api/visit", allowReloginRetry: false)
    }

    func fetchUsers() async throws -> [AdminUserItem] {
        let res: AdminUsersResponse = try await requestJSON(path: "/api/admin/users")
        return res.list ?? []
    }

    // MARK: - Moments

    func fetchMoments() async throws -> [Moment] {
        let res: MomentsListResponse = try await requestJSON(path: "/api/moments", allowReloginRetry: false)
        return (res.list ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    func fetchMomentComments() async throws -> [String: [SiteMomentComment]] {
        let res: MomentCommentsMapResponse = try await requestJSON(path: "/api/moment-comments", allowReloginRetry: false)
        return res.map ?? [:]
    }

    func publishMoment(
        text: String,
        images: [String],
        video: String? = nil,
        videoDuration: Int = 0,
        song: MomentSong? = nil
    ) async throws -> Moment {
        var payload: [String: Any] = [
            "text": text,
            "images": images
        ]
        if let video, !video.isEmpty {
            payload["video"] = video
            if videoDuration > 0 {
                payload["videoDuration"] = videoDuration
            }
        }
        if let song, song.isValid {
            payload["song"] = [
                "id": song.id,
                "title": song.title,
                "artist": song.artist,
                "cover": song.cover.isEmpty ? "/api/music/cover?id=\(song.id)" : song.cover
            ]
        }

        let res: PublishMomentResponse = try await requestJSON(
            path: "/api/admin/moments",
            method: "POST",
            jsonBody: payload
        )
        if res.ok == true, let item = res.item {
            return item
        }
        throw BlogAPIError.serverError(400, res.error ?? "发布失败")
    }

    func deleteMoment(id: Int64) async throws {
        let res: BasicResponse = try await requestJSON(
            path: "/api/admin/moments/\(id)",
            method: "DELETE"
        )
        if res.ok != true {
            throw BlogAPIError.serverError(400, res.error ?? "删除失败")
        }
    }

    // MARK: - Media Upload (PUT /api/admin/upload?name=...)

    func uploadImageData(
        _ data: Data,
        fileExtension: String = "jpg",
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> String {
        let ext = fileExtension.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let safeExt = ["jpg", "jpeg", "png", "gif", "webp"].contains(ext) ? ext : "jpg"
        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        let rand = UUID().uuidString.prefix(6).lowercased()
        let fileName = "moment-\(stamp)-\(rand).\(safeExt)"
        let mime: String = {
            switch safeExt {
            case "png": return "image/png"
            case "gif": return "image/gif"
            case "webp": return "image/webp"
            default: return "image/jpeg"
            }
        }()
        return try await uploadDataInternal(data: data, fileName: fileName, contentType: mime, allowRetry: true, onProgress: onProgress)
    }

    private func uploadDataInternal(
        data: Data,
        fileName: String,
        contentType: String,
        allowRetry: Bool,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> String {
        let encodedName = fileName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? fileName
        var req = try makeRequest(path: "/api/admin/upload?name=\(encodedName)", method: "PUT", timeout: 120)
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")

        let delegate = onProgress.map { UploadProgressDelegate(handler: $0) }
        let (respData, resp): (Data, URLResponse)
        do {
            (respData, resp) = try await session.upload(for: req, from: data, delegate: delegate)
        } catch {
            throw BlogAPIError.network(error.localizedDescription)
        }
        guard let http = resp as? HTTPURLResponse else {
            throw BlogAPIError.network("无效的上传响应")
        }
        if http.statusCode == 401, allowRetry, autoReloginEnabled, let pw = KeychainStore.load(.adminPassword), !pw.isEmpty {
            try await login(password: pw, rememberPassword: true)
            return try await uploadDataInternal(data: data, fileName: fileName, contentType: contentType, allowRetry: false, onProgress: onProgress)
        }
        let decoded = try? decoder.decode(UploadResponse.self, from: respData)
        guard http.statusCode == 200, decoded?.ok == true, let rawURL = decoded?.url, !rawURL.isEmpty else {
            throw BlogAPIError.serverError(http.statusCode, decoded?.error ?? "图片上传失败 (HTTP \(http.statusCode))")
        }
        return rawURL.hasPrefix("/") ? rawURL : "/" + rawURL
    }

    func uploadVideoFile(
        _ fileURL: URL,
        fileExtension: String = "mp4",
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> String {
        let ext = fileExtension.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let safeExt = ["mp4", "mov", "webm"].contains(ext) ? ext : "mp4"
        let stamp = Int64(Date().timeIntervalSince1970 * 1000)
        let rand = UUID().uuidString.prefix(6).lowercased()
        let fileName = "moment-video-\(stamp)-\(rand).\(safeExt)"
        let mime: String = {
            switch safeExt {
            case "mov": return "video/quicktime"
            case "webm": return "video/webm"
            default: return "video/mp4"
            }
        }()
        return try await uploadFileInternal(fileURL: fileURL, fileName: fileName, contentType: mime, allowRetry: true, onProgress: onProgress)
    }

    private func uploadFileInternal(
        fileURL: URL,
        fileName: String,
        contentType: String,
        allowRetry: Bool,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> String {
        let encodedName = fileName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? fileName
        var req = try makeRequest(path: "/api/admin/upload?name=\(encodedName)", method: "PUT", timeout: 300)
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")

        let delegate = onProgress.map { UploadProgressDelegate(handler: $0) }
        let (respData, resp): (Data, URLResponse)
        do {
            (respData, resp) = try await session.upload(for: req, fromFile: fileURL, delegate: delegate)
        } catch {
            throw BlogAPIError.network(error.localizedDescription)
        }
        guard let http = resp as? HTTPURLResponse else {
            throw BlogAPIError.network("无效的视频上传响应")
        }
        if http.statusCode == 401, allowRetry, autoReloginEnabled, let pw = KeychainStore.load(.adminPassword), !pw.isEmpty {
            try await login(password: pw, rememberPassword: true)
            return try await uploadFileInternal(fileURL: fileURL, fileName: fileName, contentType: contentType, allowRetry: false, onProgress: onProgress)
        }
        let decoded = try? decoder.decode(UploadResponse.self, from: respData)
        guard http.statusCode == 200, decoded?.ok == true, let rawURL = decoded?.url, !rawURL.isEmpty else {
            throw BlogAPIError.serverError(http.statusCode, decoded?.error ?? "视频上传失败 (HTTP \(http.statusCode))")
        }
        return rawURL.hasPrefix("/") ? rawURL : "/" + rawURL
    }

    // MARK: - Music

    func searchMusic(query: String, limit: Int = 12) async throws -> [SongSearchItem] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return [] }

        // Direct NetEase link or numeric song ID detection
        if let directId = Self.extractSongId(from: clean) {
            if let item = try await lookupSong(id: directId) {
                return [item]
            }
            return []
        }

        let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? clean
        let res: SongSearchResponse = try await requestJSON(
            path: "/api/music/search?q=\(encoded)&limit=\(limit)",
            allowReloginRetry: false
        )
        return res.list ?? []
    }

    func lookupSong(id: String) async throws -> SongSearchItem? {
        let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.allSatisfy(\.isNumber) else { return nil }
        let res: SongDetailResponse = try await requestJSON(
            path: "/api/music/song?id=\(clean)",
            allowReloginRetry: false
        )
        return res.ok == true ? res.toSearchItem() : nil
    }

    func fetchPlaylist() async throws -> [PlaylistSong] {
        let res: DataValueResponse<[PlaylistSong]> = try await requestJSON(
            path: "/api/data/songs",
            allowReloginRetry: false
        )
        return res.value ?? []
    }

    static func extractSongId(from input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed.allSatisfy(\.isNumber) && trimmed.count <= 20 {
            return trimmed
        }
        if let range = trimmed.range(of: #"[?&]id=(\d{1,20})"#, options: .regularExpression) {
            let sub = String(trimmed[range])
            if let eq = sub.firstIndex(of: "=") {
                return String(sub[sub.index(after: eq)...])
            }
        }
        return nil
    }

    // MARK: - Mood Calendar

    func fetchMoods() async throws -> [MoodRecord] {
        let res: DataValueResponse<[MoodRecord]> = try await requestJSON(
            path: "/api/data/moods",
            allowReloginRetry: false
        )
        return res.value ?? []
    }

    func saveMoods(_ records: [MoodRecord]) async throws {
        let rawList: [[String: Any]] = records.map { rec in
            var dict: [String: Any] = ["date": rec.date, "mood": rec.mood]
            if let at = rec.at { dict["at"] = at }
            return dict
        }
        let res: BasicResponse = try await requestJSON(
            path: "/api/admin/data/moods",
            method: "PUT",
            jsonBody: ["value": rawList]
        )
        if res.ok != true {
            throw BlogAPIError.serverError(400, res.error ?? "心情保存失败")
        }
    }

    // MARK: - Terminal Logs (Read-Only)

    func fetchLogs(
        category: LogCategory = .all,
        query: String = "",
        since: Int = 0,
        limit: Int = 300
    ) async throws -> LogsResponse {
        var parts = ["cat=\(category.rawValue)", "limit=\(limit)"]
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty, let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            parts.append("q=\(enc)")
        }
        if since > 0 {
            parts.append("since=\(since)")
        }
        return try await requestJSON(path: "/api/admin/logs?\(parts.joined(separator: "&"))")
    }

    func clearLogs() async throws {
        let res: BasicResponse = try await requestJSON(path: "/api/admin/logs/clear", method: "POST")
        if res.ok != true {
            throw BlogAPIError.serverError(400, res.error ?? "清空失败")
        }
    }

    func runLogCommand(_ cmd: String) async throws -> LogCommandResponse {
        try await requestJSON(
            path: "/api/admin/logs/cmd",
            method: "POST",
            jsonBody: ["cmd": cmd]
        )
    }
}
