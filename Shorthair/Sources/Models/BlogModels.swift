import Foundation

// MARK: - Resilient Decoding Primitives
// Historical QQ/NetEase records in blog.db occasionally mix Int/String IDs or optional timestamps.

struct FlexibleString: Codable, Hashable, Sendable {
    let value: String

    init(_ value: String) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            value = s
        } else if let i = try? c.decode(Int64.self) {
            value = String(i)
        } else if let d = try? c.decode(Double.self) {
            value = String(Int64(d))
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

struct FlexibleInt64: Codable, Hashable, Sendable {
    let value: Int64

    init(_ value: Int64) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int64.self) {
            value = i
        } else if let d = try? c.decode(Double.self) {
            value = Int64(d)
        } else if let s = try? c.decode(String.self), let parsed = Int64(s) {
            value = parsed
        } else {
            value = 0
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(value)
    }
}

// MARK: - Generic API Envelopes

struct BasicResponse: Decodable {
    let ok: Bool?
    let error: String?
    let message: String?
}

struct DataValueResponse<T: Decodable>: Decodable {
    let ok: Bool?
    let value: T?
    let error: String?
}

struct UploadResponse: Decodable {
    let ok: Bool?
    let name: String?
    let size: Int64?
    let url: String?
    let error: String?
}

// MARK: - Site & Stats

struct SiteSettings: Codable, Equatable {
    var titlePrefix: String
    var glassBlur: Double
    var glassAlpha: Double
    var avatar: String
    var avatarDecorations: [String]
    var festivalMode: String
    var cursorTrail: String
    var bgVideo: String

    static let `default` = SiteSettings(
        titlePrefix: "shorthair's blog for",
        glassBlur: 12,
        glassAlpha: 0.72,
        avatar: "/ziyuan/touxiang/avatar-christmas.jpg",
        avatarDecorations: [],
        festivalMode: "auto",
        cursorTrail: "auto",
        bgVideo: "ephemeral"
    )

    init(
        titlePrefix: String,
        glassBlur: Double,
        glassAlpha: Double,
        avatar: String,
        avatarDecorations: [String],
        festivalMode: String,
        cursorTrail: String,
        bgVideo: String
    ) {
        self.titlePrefix = titlePrefix
        self.glassBlur = glassBlur
        self.glassAlpha = glassAlpha
        self.avatar = avatar
        self.avatarDecorations = avatarDecorations
        self.festivalMode = festivalMode
        self.cursorTrail = cursorTrail
        self.bgVideo = bgVideo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        titlePrefix = (try? c.decode(String.self, forKey: .titlePrefix)) ?? "shorthair's blog for"
        glassBlur = (try? c.decode(Double.self, forKey: .glassBlur)) ?? 12
        glassAlpha = (try? c.decode(Double.self, forKey: .glassAlpha)) ?? 0.72
        avatar = (try? c.decode(String.self, forKey: .avatar)) ?? "/ziyuan/touxiang/avatar-christmas.jpg"
        avatarDecorations = (try? c.decode([String].self, forKey: .avatarDecorations)) ?? []
        festivalMode = (try? c.decode(String.self, forKey: .festivalMode)) ?? "auto"
        cursorTrail = (try? c.decode(String.self, forKey: .cursorTrail)) ?? "auto"
        bgVideo = (try? c.decode(String.self, forKey: .bgVideo)) ?? "ephemeral"
    }
}

struct SiteSettingsResponse: Decodable {
    let ok: Bool?
    let settings: SiteSettings?
}

struct VisitStatsResponse: Decodable {
    let ok: Bool?
    let count: Int?
    let lastVisitAt: Double?
}

struct AdminUserItem: Decodable, Identifiable {
    let id: Int
    let name: String
    let online: Bool?
    let lastSeenAt: Double?
    let loginCount: Int?
    let avatar: String?
}

struct AdminUsersResponse: Decodable {
    let ok: Bool?
    let list: [AdminUserItem]?
}

// MARK: - Moments & Music Sharing

struct MomentSong: Codable, Hashable, Sendable {
    let id: String
    let title: String
    let artist: String
    let cover: String

    enum CodingKeys: String, CodingKey {
        case id, title, name, artist, cover
    }

    init(id: String, title: String, artist: String, cover: String) {
        self.id = id
        self.title = title
        self.artist = artist
        self.cover = cover
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawId = (try? c.decode(FlexibleString.self, forKey: .id))?.value ?? ""
        self.id = rawId.trimmingCharacters(in: .whitespacesAndNewlines)
        let decodedTitle = (try? c.decode(String.self, forKey: .title))
            ?? (try? c.decode(String.self, forKey: .name))
            ?? ""
        self.title = decodedTitle
        self.artist = (try? c.decode(String.self, forKey: .artist)) ?? ""
        self.cover = (try? c.decode(String.self, forKey: .cover)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(artist, forKey: .artist)
        try c.encode(cover, forKey: .cover)
    }

    var isValid: Bool {
        !id.isEmpty && id.allSatisfy(\.isNumber)
    }

    var displayTitle: String {
        title.isEmpty ? "网易云歌曲 \(id)" : title
    }

    var displayLabel: String {
        artist.isEmpty ? displayTitle : "\(displayTitle) - \(artist)"
    }
}

struct LegacyMomentReply: Decodable, Hashable, Identifiable {
    var id: String { "\(name)-\(time ?? 0)-\(text.prefix(16))" }
    let name: String
    let text: String
    let time: Double?

    enum CodingKeys: String, CodingKey { case name, text, time }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? c.decode(String.self, forKey: .name)) ?? "匿名"
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        time = try? c.decode(Double.self, forKey: .time)
    }
}

struct LegacyMomentComment: Decodable, Hashable, Identifiable {
    var id: String { "\(name)-\(time ?? 0)-\(text.prefix(16))" }
    let name: String
    let text: String
    let time: Double?
    let replies: [LegacyMomentReply]

    enum CodingKeys: String, CodingKey { case name, text, time, replies }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? c.decode(String.self, forKey: .name)) ?? "匿名"
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        time = try? c.decode(Double.self, forKey: .time)
        replies = (try? c.decode([LegacyMomentReply].self, forKey: .replies)) ?? []
    }
}

struct SiteMomentComment: Decodable, Hashable, Identifiable {
    let id: Int64
    let momentId: Int64
    let userId: Int?
    let userName: String
    let text: String
    let createdAt: Double
    let avatar: String?

    enum CodingKeys: String, CodingKey {
        case id, momentId, userId, userName, text, createdAt, avatar
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(FlexibleInt64.self, forKey: .id))?.value ?? 0
        momentId = (try? c.decode(FlexibleInt64.self, forKey: .momentId))?.value ?? 0
        userId = try? c.decode(Int.self, forKey: .userId)
        userName = (try? c.decode(String.self, forKey: .userName)) ?? "匿名"
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        createdAt = (try? c.decode(Double.self, forKey: .createdAt)) ?? 0
        avatar = try? c.decode(String.self, forKey: .avatar)
    }
}

struct MomentCommentsMapResponse: Decodable {
    let ok: Bool?
    let map: [String: [SiteMomentComment]]?
    let count: Int?
}

struct Moment: Decodable, Identifiable, Hashable {
    let id: Int64
    let text: String
    let image: String
    let images: [String]
    let video: String
    let isVideo: Bool
    let isLivePhoto: Bool
    let videoDuration: Int
    let source: String
    let song: MomentSong?
    let comments: [LegacyMomentComment]
    let createdAt: Double

    enum CodingKeys: String, CodingKey {
        case id, text, image, images, video, isVideo, isLivePhoto, videoDuration, source, song, comments, createdAt
    }

    init(
        id: Int64,
        text: String,
        image: String = "",
        images: [String] = [],
        video: String = "",
        isVideo: Bool = false,
        isLivePhoto: Bool = false,
        videoDuration: Int = 0,
        source: String = "",
        song: MomentSong? = nil,
        comments: [LegacyMomentComment] = [],
        createdAt: Double
    ) {
        self.id = id
        self.text = text
        self.image = image
        self.images = images
        self.video = video
        self.isVideo = isVideo
        self.isLivePhoto = isLivePhoto
        self.videoDuration = videoDuration
        self.source = source
        self.song = song
        self.comments = comments
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(FlexibleInt64.self, forKey: .id))?.value ?? 0
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        image = (try? c.decode(String.self, forKey: .image)) ?? ""
        images = (try? c.decode([String].self, forKey: .images)) ?? []
        video = (try? c.decode(String.self, forKey: .video)) ?? ""
        isVideo = (try? c.decode(Bool.self, forKey: .isVideo)) ?? false
        isLivePhoto = (try? c.decode(Bool.self, forKey: .isLivePhoto)) ?? false
        videoDuration = (try? c.decode(Int.self, forKey: .videoDuration)) ?? 0
        source = (try? c.decode(String.self, forKey: .source)) ?? ""
        let decodedSong = try? c.decode(MomentSong.self, forKey: .song)
        song = (decodedSong?.isValid == true) ? decodedSong : nil
        comments = (try? c.decode([LegacyMomentComment].self, forKey: .comments)) ?? []
        createdAt = (try? c.decode(Double.self, forKey: .createdAt)) ?? 0
    }

    static func isVideoPath(_ raw: String) -> Bool {
        let lower = raw.lowercased().split(separator: "?").first.map(String.init) ?? raw.lowercased()
        return lower.hasSuffix(".mp4") || lower.hasSuffix(".webm") || lower.hasSuffix(".mov")
    }

    /// Clean list of photo paths (excluding videos), mirroring moments.js `getImageList`.
    var photoPaths: [String] {
        let base = images.isEmpty ? (image.isEmpty ? [] : [image]) : images
        return base.filter { !$0.isEmpty && !Self.isVideoPath($0) }
    }

    /// Playable video path if present.
    var playableVideoPath: String? {
        if !video.isEmpty { return video }
        let base = images.isEmpty ? (image.isEmpty ? [] : [image]) : images
        return base.first(where: { Self.isVideoPath($0) })
    }

    var createdDate: Date {
        Date(timeIntervalSince1970: createdAt / 1000.0)
    }
}

struct MomentsListResponse: Decodable {
    let ok: Bool?
    let list: [Moment]?
    let error: String?
}

struct PublishMomentResponse: Decodable {
    let ok: Bool?
    let item: Moment?
    let error: String?
}

// MARK: - Music Search & Playlist

struct SongSearchItem: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let artist: String
    let album: String
    let cover: String
    let duration: Int

    enum CodingKeys: String, CodingKey {
        case id, name, artist, album, cover, duration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(FlexibleString.self, forKey: .id))?.value ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        artist = (try? c.decode(String.self, forKey: .artist)) ?? ""
        album = (try? c.decode(String.self, forKey: .album)) ?? ""
        cover = (try? c.decode(String.self, forKey: .cover)) ?? ""
        duration = (try? c.decode(Int.self, forKey: .duration)) ?? 0
    }

    var durationFormatted: String {
        guard duration > 0 else { return "" }
        return String(format: "%d:%02d", duration / 60, duration % 60)
    }

    func toMomentSong() -> MomentSong {
        MomentSong(
            id: id,
            title: name.isEmpty ? "网易云歌曲 \(id)" : name,
            artist: artist,
            cover: "/api/music/cover?id=\(id)"
        )
    }
}

struct SongSearchResponse: Decodable {
    let ok: Bool?
    let list: [SongSearchItem]?
    let error: String?
}

struct SongDetailResponse: Decodable {
    let ok: Bool?
    let id: FlexibleString?
    let name: String?
    let artist: String?
    let album: String?
    let cover: String?
    let duration: Int?
    let error: String?

    func toSearchItem() -> SongSearchItem? {
        guard let songId = id?.value, !songId.isEmpty else { return nil }
        return SongSearchItem(
            id: songId,
            name: name ?? "",
            artist: artist ?? "",
            album: album ?? "",
            cover: cover ?? "",
            duration: duration ?? 0
        )
    }
}

extension SongSearchItem {
    init(id: String, name: String, artist: String, album: String, cover: String, duration: Int) {
        self.id = id
        self.name = name
        self.artist = artist
        self.album = album
        self.cover = cover
        self.duration = duration
    }
}

struct PlaylistSong: Decodable, Identifiable, Hashable {
    let id: String
    let name: String

    enum CodingKeys: String, CodingKey { case id, name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(FlexibleString.self, forKey: .id))?.value ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
    }

    var parsedTitleAndArtist: (title: String, artist: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("网易云歌曲 \(id)", "") }
        if let range = trimmed.range(of: " - ", options: .backwards) {
            let t = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let a = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !t.isEmpty && !a.isEmpty { return (t, a) }
        }
        return (trimmed, "")
    }
}

// MARK: - Mood Calendar & Stickers

struct MoodRecord: Codable, Hashable, Identifiable {
    var id: String { date }
    var date: String     // "YYYY-MM-DD"
    var mood: String     // "s01"..."s17"
    var at: Double?

    init(date: String, mood: String, at: Double? = Date().timeIntervalSince1970 * 1000) {
        self.date = date
        self.mood = mood
        self.at = at
    }
}

struct MoodSticker: Identifiable, Hashable {
    let id: String
    let assetName: String
    let name: String
    let score: Int       // 1...10 happiness index matching mood.js exactly
}

enum MoodStickerCatalog {
    static let all: [MoodSticker] = [
        MoodSticker(id: "s01", assetName: "mood-01", name: "心动",   score: 7),
        MoodSticker(id: "s02", assetName: "mood-02", name: "心动",   score: 8),
        MoodSticker(id: "s03", assetName: "mood-03", name: "平静",   score: 5),
        MoodSticker(id: "s04", assetName: "mood-04", name: "发呆",   score: 4),
        MoodSticker(id: "s05", assetName: "mood-05", name: "难过",   score: 1),
        MoodSticker(id: "s06", assetName: "mood-06", name: "开心",   score: 9),
        MoodSticker(id: "s07", assetName: "mood-07", name: "兴奋",   score: 8),
        MoodSticker(id: "s08", assetName: "mood-08", name: "生气",   score: 2),
        MoodSticker(id: "s09", assetName: "mood-09", name: "兴奋",   score: 8),
        MoodSticker(id: "s11", assetName: "mood-11", name: "晕乎乎", score: 3),
        MoodSticker(id: "s16", assetName: "mood-16", name: "紧张",   score: 3),
        MoodSticker(id: "s17", assetName: "mood-17", name: "激动",   score: 9)
    ]

    static let byId: [String: MoodSticker] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static func sticker(for id: String) -> MoodSticker? {
        byId[id]
    }
}

// MARK: - Read-Only Terminal Logs

enum LogCategory: String, CaseIterable, Identifiable {
    case all
    case error
    case security
    case sys
    case http

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all:      return "全部"
        case .error:    return "报错"
        case .security: return "安全"
        case .sys:      return "系统"
        case .http:     return "API"
        }
    }
}

struct LogEntry: Decodable, Identifiable, Hashable {
    var id: Int { seq }
    let seq: Int
    let ts: Double
    let level: String
    let cat: String
    let msg: String
    let ip: String?
    let status: Int?
    let ms: Int?
    let method: String?
    let path: String?

    var tagLabel: String {
        if level == "error" { return "ERR" }
        if level == "security" || cat == "security" { return "SEC" }
        if level == "warn" { return "WRN" }
        if cat == "sys" { return "SYS" }
        return "API"
    }

    var formattedTime: String {
        let d = Date(timeIntervalSince1970: ts / 1000.0)
        return DateFormatters.logTime.string(from: d)
    }
}

struct LogCounts: Decodable, Equatable {
    let all: Int
    let error: Int
    let warn: Int
    let security: Int
    let sys: Int
    let http: Int

    static let empty = LogCounts(all: 0, error: 0, warn: 0, security: 0, sys: 0, http: 0)
}

struct LogsResponse: Decodable {
    let ok: Bool?
    let latestSeq: Int?
    let counts: LogCounts?
    let uptimeSec: Int?
    let memRssMb: Double?
    let memHeapMb: Double?
    let nodeVersion: String?
    let list: [LogEntry]?
    let error: String?
}

struct LogCommandResponse: Decodable {
    let ok: Bool?
    let cmd: String?
    let allowed: Bool?
    let lines: [String]?
    let error: String?
}

struct TerminalCommandBlock: Identifiable, Hashable {
    let id = UUID()
    let ts: Date
    let cmd: String
    let allowed: Bool
    let lines: [String]
}

// MARK: - Shared Date Formatters

enum DateFormatters {
    static let logTime: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm:ss"
        return f
    }()

    static let momentShort: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    static let momentFull: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f
    }()

    static let commentDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M-dd"
        return f
    }()

    static let dayKey: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func relativeMomentString(from date: Date) -> String {
        let diff = Date().timeIntervalSince(date)
        if diff < 60 { return "刚刚" }
        if diff < 3600 { return "\(Int(diff / 60)) 分钟前" }
        if diff < 86400 && Calendar.current.isDateInToday(date) {
            return "\(Int(diff / 3600)) 小时前"
        }
        if Calendar.current.isDateInYesterday(date) {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            return "昨天 \(f.string(from: date))"
        }
        let yearNow = Calendar.current.component(.year, from: Date())
        let yearItem = Calendar.current.component(.year, from: date)
        return yearNow == yearItem ? momentShort.string(from: date) : momentFull.string(from: date)
    }
}
