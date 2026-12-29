import Foundation
import UIKit

enum UploadState: Equatable {
    case queued
    case uploading(Double)
    case uploaded(String)
    case failed(String)

    var isUploading: Bool {
        if case .uploading = self { return true }
        if case .queued = self { return true }
        return false
    }

    var uploadedPath: String? {
        if case let .uploaded(path) = self { return path }
        return nil
    }

    var failedMessage: String? {
        if case let .failed(msg) = self { return msg }
        return nil
    }

    var progress: Double {
        switch self {
        case .queued: return 0.05
        case let .uploading(p): return min(max(p, 0.05), 0.99)
        case .uploaded: return 1.0
        case .failed: return 0.0
        }
    }
}

struct LocalPhotoAttachment: Identifiable {
    let id: UUID
    var previewImage: UIImage?
    var uploadData: Data?
    var fileExtension: String
    var uploadState: UploadState

    init(
        id: UUID = UUID(),
        previewImage: UIImage? = nil,
        uploadData: Data? = nil,
        fileExtension: String = "jpg",
        uploadState: UploadState = .queued
    ) {
        self.id = id
        self.previewImage = previewImage
        self.uploadData = uploadData
        self.fileExtension = fileExtension
        self.uploadState = uploadState
    }

    /// Restores an already-uploaded photo from a saved WeChat-style draft.
    static func fromUploadedPath(_ path: String) -> LocalPhotoAttachment {
        LocalPhotoAttachment(
            previewImage: nil,
            uploadData: nil,
            fileExtension: "jpg",
            uploadState: .uploaded(path)
        )
    }
}

struct LocalVideoAttachment: Identifiable {
    let id: UUID
    var localFileURL: URL?
    var thumbnail: UIImage?
    var duration: Int
    var fileExtension: String
    var uploadState: UploadState

    init(
        id: UUID = UUID(),
        localFileURL: URL? = nil,
        thumbnail: UIImage? = nil,
        duration: Int = 0,
        fileExtension: String = "mp4",
        uploadState: UploadState = .queued
    ) {
        self.id = id
        self.localFileURL = localFileURL
        self.thumbnail = thumbnail
        self.duration = duration
        self.fileExtension = fileExtension
        self.uploadState = uploadState
    }

    var formattedDuration: String {
        guard duration > 0 else { return "视频" }
        return String(format: "%d:%02d", duration / 60, duration % 60)
    }
}

struct MomentDraft: Codable, Equatable {
    var text: String
    var uploadedImagePaths: [String]
    var uploadedVideoPath: String?
    var videoDuration: Int
    var selectedSong: MomentSong?
    var savedAt: Date

    var isEmpty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && uploadedImagePaths.isEmpty
            && (uploadedVideoPath?.isEmpty ?? true)
            && selectedSong == nil
    }
}
