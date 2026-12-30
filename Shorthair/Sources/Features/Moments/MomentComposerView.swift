import AVFoundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Transferable video file wrapper so PhotosPicker streams large iPhone clips directly to disk
/// instead of loading hundreds of MB into memory.
struct PickedMovieFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mp4" : received.file.pathExtension
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent("moment-clip-\(UUID().uuidString).\(ext)")
            if FileManager.default.fileExists(atPath: dest.path) {
                try? FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: received.file, to: dest)
            return Self(url: dest)
        }
    }
}

/// ★ WeChat Moments (朋友圈) inspired composer tailored to shorthair's stationery aesthetic:
/// - Clean top Cancel / Publish bar with native "保留草稿" dialog
/// - Fluid distraction-free text editor + keyboard shortcut bar
/// - Authentic 3×3 nine-grid with background parallel upload, circular progress, drag-to-reorder & lightbox
/// - One-tap Camera, Video clip upload, Clipboard image paste, and NetEase Music picker + audition
struct MomentComposerView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let appState: AppState
    let onPublished: (Moment) -> Void

    private let maxPhotos = 9

    @State private var text = ""
    @State private var photoAttachments: [LocalPhotoAttachment] = []
    @State private var videoAttachment: LocalVideoAttachment?
    @State private var selectedSong: MomentSong?

    @State private var photoPickerItems: [PhotosPickerItem] = []
    @State private var videoPickerItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showVideoPicker = false
    @State private var showCamera = false
    @State private var showSongPicker = false
    @State private var showDiscardDialog = false
    @State private var lightbox: LightboxPresentation?

    @State private var isPublishing = false
    @State private var publishError: String?
    @State private var restoredDraftBadge = false
    @State private var hasClipboardImage = false

    @FocusState private var textFocused: Bool

    private var isUploadingAny: Bool {
        photoAttachments.contains { $0.uploadState.isUploading }
            || (videoAttachment?.uploadState.isUploading ?? false)
    }

    private var hasFailedUploads: Bool {
        photoAttachments.contains { $0.uploadState.failedMessage != nil }
            || (videoAttachment?.uploadState.failedMessage != nil)
    }

    private var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !photoAttachments.isEmpty
            || videoAttachment != nil
            || selectedSong != nil
    }

    private var canPublish: Bool {
        hasContent && !isUploadingAny && !hasFailedUploads && !isPublishing
    }

    private var uploadedImagePaths: [String] {
        photoAttachments.compactMap(\.uploadState.uploadedPath)
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(spacing: 0) {
            BlogTopBar(
                leading: {
                    Button {
                        handleCancel()
                    } label: {
                        Text("取消")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(p.inkSecondary)
                            .frame(minWidth: 44, minHeight: 36, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                },
                center: {
                    VStack(spacing: 1) {
                        Text("发说说")
                            .font(BlogFont.serif(17.5, weight: .semibold))
                            .foregroundStyle(p.ink)
                        if isUploadingAny {
                            Text("媒体上传中…")
                                .font(.system(size: 10.5))
                                .foregroundStyle(p.rose)
                        }
                    }
                },
                trailing: {
                    publishToolbarButton(p: p)
                        .fixedSize()
                }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if restoredDraftBadge {
                        draftRestoredBanner(p: p)
                    }

                    writingCanvasCard(p: p)

                    if let publishError {
                        publishErrorBanner(publishError, p: p)
                    }

                    weChatOptionsSection(p: p)

                    Spacer(minLength: 32)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if textFocused {
                keyboardAccessoryRow(p: p)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                    .overlay(alignment: .top) {
                        Rectangle().fill(p.hairline).frame(height: 0.6)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background {
            BlogBackgroundView(snowfallEnabled: false)
        }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $photoPickerItems,
            maxSelectionCount: max(1, maxPhotos - photoAttachments.count),
            matching: .images
        )
        .photosPicker(
            isPresented: $showVideoPicker,
            selection: $videoPickerItem,
            matching: .videos
        )
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(allowVideo: photoAttachments.isEmpty) { result in
                handleCameraResult(result)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showSongPicker) {
            SongPickerSheet(
                api: appState.api,
                audioPlayer: appState.audioPlayer,
                selectedSong: selectedSong,
                onSelect: { song in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        selectedSong = song
                    }
                    autoSaveDraft()
                }
            )
        }
        .fullScreenCover(item: $lightbox) { pres in
            MediaLightboxView(presentation: pres)
        }
        .confirmationDialog(
            "保留此次编辑？",
            isPresented: $showDiscardDialog,
            titleVisibility: .visible
        ) {
            Button("保留草稿") {
                autoSaveDraft()
                Haptics.light()
                dismiss()
            }
            Button("不保留", role: .destructive) {
                DraftStore.clear()
                appState.hasSavedDraft = false
                Haptics.light()
                dismiss()
            }
            Button("继续编辑", role: .cancel) {}
        } message: {
            Text("保留后，下次打开「发说说」会自动恢复文字、已传图片和选好的歌曲。")
        }
        .onChange(of: photoPickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            let batch = newItems
            photoPickerItems = []
            processPickedPhotos(batch)
        }
        .onChange(of: videoPickerItem) { _, newItem in
            guard let newItem else { return }
            videoPickerItem = nil
            processPickedVideo(newItem)
        }
        .onChange(of: text) { _, _ in
            autoSaveDraft()
        }
        .onAppear {
            hasClipboardImage = UIPasteboard.general.hasImages
            restoreDraftIfNeeded()
            // Softly focus editor when starting fresh
            if text.isEmpty && photoAttachments.isEmpty && selectedSong == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    textFocused = true
                }
            }
        }
    }

    // MARK: - Subviews

    private func draftRestoredBanner(p: BlogPalette) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.text")
                .font(.system(size: 12))
            Text("已自动恢复上次草稿")
                .font(.system(size: 12.5, weight: .medium))
            Spacer()
            Button("清空") {
                Haptics.light()
                clearAllContent()
                DraftStore.clear()
                appState.hasSavedDraft = false
                withAnimation { restoredDraftBadge = false }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(p.rose)
        }
        .foregroundStyle(p.inkSecondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(p.sakuraSoft.opacity(0.65))
        )
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func writingCanvasCard(p: BlogPalette) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("这一刻的想法…")
                        .font(.system(size: 17))
                        .foregroundStyle(p.inkMuted.opacity(0.75))
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.system(size: 17))
                    .foregroundStyle(p.ink)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 112)
                    .focused($textFocused)
            }

            if let video = videoAttachment {
                videoPreviewCard(video: video, p: p)
            } else {
                MomentMediaGridView(
                    attachments: $photoAttachments,
                    pickerItems: $photoPickerItems,
                    maxCount: maxPhotos,
                    api: appState.api,
                    onTapAttachment: { idx in openComposerLightbox(at: idx) },
                    onRemoveAttachment: { id in
                        photoAttachments.removeAll { $0.id == id }
                        autoSaveDraft()
                    },
                    onRetryAttachment: { id in retryPhotoUpload(id: id) }
                )
            }

            if let song = selectedSong {
                selectedSongCard(song: song, p: p)
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .blogPaperCard(cornerRadius: 18, padding: 16)
    }

    private func publishErrorBanner(_ message: String, p: BlogPalette) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
            Text(message)
                .font(.system(size: 13))
        }
        .foregroundStyle(p.danger)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(p.danger.opacity(0.11))
        )
    }

    private func weChatOptionsSection(p: BlogPalette) -> some View {
        VStack(spacing: 0) {
            optionRow(
                icon: "music.note",
                iconColor: p.rose,
                title: "分享歌曲",
                detail: selectedSong?.displayTitle ?? "搜网易云 / 我的歌单",
                hasValue: selectedSong != nil,
                p: p
            ) {
                Haptics.light()
                textFocused = false
                showSongPicker = true
            }

            Divider()
                .overlay(p.hairline)
                .padding(.leading, 48)

            optionRow(
                icon: "camera",
                iconColor: p.lavender,
                title: "拍摄照片 / 视频",
                detail: CameraPicker.isAvailable ? "调用系统相机" : "当前设备无相机",
                hasValue: false,
                p: p
            ) {
                guard CameraPicker.isAvailable else {
                    appState.showToast("当前设备不支持相机", isError: true)
                    return
                }
                if photoAttachments.count >= maxPhotos {
                    appState.showToast("最多添加 9 张图片", isError: true)
                    return
                }
                Haptics.light()
                textFocused = false
                showCamera = true
            }

            if videoAttachment == nil {
                Divider()
                    .overlay(p.hairline)
                    .padding(.leading, 48)

                optionRow(
                    icon: "video",
                    iconColor: Color(hex: 0x60A5FA),
                    title: "添加短视频",
                    detail: photoAttachments.isEmpty ? "支持 mp4 / mov" : "将替换已选图片",
                    hasValue: false,
                    p: p
                ) {
                    Haptics.light()
                    textFocused = false
                    showVideoPicker = true
                }
            }

            if hasClipboardImage && videoAttachment == nil && photoAttachments.count < maxPhotos {
                Divider()
                    .overlay(p.hairline)
                    .padding(.leading, 48)

                optionRow(
                    icon: "doc.on.clipboard",
                    iconColor: p.ok,
                    title: "粘贴剪贴板图片",
                    detail: "一键加入九宫格",
                    hasValue: true,
                    p: p
                ) {
                    pasteClipboardImage()
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(p.cardBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(p.cardBorder, lineWidth: 1)
                )
        )
    }

    private func publishToolbarButton(p: BlogPalette) -> some View {
        Button {
            publish()
        } label: {
            HStack(spacing: 5) {
                if isPublishing {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white)
                }
                Text(isPublishing ? "发表中" : "发表")
                    .font(.system(size: 14.5, weight: .semibold))
            }
            .foregroundStyle(canPublish ? .white : p.inkMuted)
            .padding(.horizontal, 15)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(
                    canPublish
                        ? AnyShapeStyle(p.roseButtonGradient)
                        : AnyShapeStyle(p.cardSubBg)
                )
            )
        }
        .disabled(!canPublish)
        .buttonStyle(.plain)
    }

    private func keyboardAccessoryRow(p: BlogPalette) -> some View {
        HStack(spacing: 16) {
            if videoAttachment == nil && photoAttachments.count < maxPhotos {
                Button {
                    showPhotoPicker = true
                } label: {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 17))
                        .foregroundStyle(p.inkSecondary)
                }
            }

            if CameraPicker.isAvailable && photoAttachments.count < maxPhotos {
                Button {
                    textFocused = false
                    showCamera = true
                } label: {
                    Image(systemName: "camera")
                        .font(.system(size: 17))
                        .foregroundStyle(p.inkSecondary)
                }
            }

            Button {
                textFocused = false
                showSongPicker = true
            } label: {
                Image(systemName: selectedSong == nil ? "music.note" : "music.note.list")
                    .font(.system(size: 17))
                    .foregroundStyle(selectedSong == nil ? p.inkSecondary : p.rose)
            }

            Spacer()

            if !text.isEmpty {
                Text("\(text.count) 字")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(p.inkMuted)
            }

            Button("完成") {
                textFocused = false
            }
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(p.rose)
        }
    }

    private func optionRow(
        icon: String,
        iconColor: Color,
        title: String,
        detail: String,
        hasValue: Bool,
        p: BlogPalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(iconColor)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 15.5, weight: .medium))
                    .foregroundStyle(p.ink)
                Spacer(minLength: 8)
                Text(detail)
                    .font(.system(size: 13))
                    .foregroundStyle(hasValue ? p.rose : p.inkMuted)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(p.inkMuted.opacity(0.6))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func selectedSongCard(song: MomentSong, p: BlogPalette) -> some View {
        let isPlaying = appState.audioPlayer.isPlayingSong(id: song.id)
        return HStack(spacing: 11) {
            CachedAsyncImage(url: appState.api.coverURL(forSongId: song.id)) {
                ZStack {
                    p.primaryGradient
                    Image(systemName: "music.note")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 46, height: 46)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(song.displayTitle)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
                Text(song.artist.isEmpty ? "网易云音乐" : song.artist)
                    .font(.system(size: 12))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button {
                appState.audioPlayer.toggle(song: song, streamURL: appState.api.streamURL(forSongId: song.id))
            } label: {
                ZStack {
                    Circle()
                        .fill(p.sakuraSoft)
                        .frame(width: 32, height: 32)
                    if isPlaying && appState.audioPlayer.isBuffering {
                        ProgressView().controlSize(.mini).tint(p.rose)
                    } else {
                        Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(p.rose)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                Haptics.light()
                if appState.audioPlayer.currentSong?.id == song.id {
                    appState.audioPlayer.stop(clearSong: true)
                }
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    selectedSong = nil
                }
                autoSaveDraft()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(p.inkMuted.opacity(0.75))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(p.cardSubBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(p.sakura.opacity(0.38), lineWidth: 1)
                )
        )
    }

    private func videoPreviewCard(video: LocalVideoAttachment, p: BlogPalette) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 195)
                    .overlay {
                        if let thumb = video.thumbnail {
                            Image(uiImage: thumb)
                                .resizable()
                                .scaledToFill()
                        } else if let remotePath = video.uploadState.uploadedPath,
                                  let remoteURL = appState.api.resolveURL(remotePath) {
                            VideoThumbnailView(url: remoteURL)
                        } else {
                            ZStack {
                                LinearGradient(
                                    colors: [Color(hex: 0x1A2033), Color(hex: 0x262038)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                Image(systemName: "film")
                                    .font(.system(size: 32))
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                        }
                    }
                    .clipped()

                // Status scrim
                switch video.uploadState {
                case .queued, .uploading:
                    Color.black.opacity(0.45)
                    VStack(spacing: 8) {
                        ProgressView(value: video.uploadState.progress)
                            .progressViewStyle(.linear)
                            .tint(.white)
                            .frame(width: 170)
                        Text("视频上传中 \(Int(video.uploadState.progress * 100))%")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                case let .failed(msg):
                    Color.black.opacity(0.58)
                    VStack(spacing: 8) {
                        Text(msg)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                        Button("重试上传") {
                            retryVideoUpload()
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(p.roseButtonGradient))
                    }
                case .uploaded:
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color(hex: 0x34D399))
                        Text("已就绪 · \(video.formattedDuration)")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.6)))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                Text("短视频附件")
                    .font(.system(size: 12.5))
                    .foregroundStyle(p.inkMuted)
                Spacer()
                Button("移除视频", role: .destructive) {
                    Haptics.light()
                    withAnimation { videoAttachment = nil }
                    autoSaveDraft()
                }
                .font(.system(size: 12.5, weight: .medium))
            }
        }
    }

    // MARK: - Media Processing & Parallel Background Upload

    private func processPickedPhotos(_ items: [PhotosPickerItem]) {
        let slots = max(0, maxPhotos - photoAttachments.count)
        let selected = Array(items.prefix(slots))
        guard !selected.isEmpty else { return }

        videoAttachment = nil
        Haptics.light()

        for pickerItem in selected {
            Task {
                guard let rawData = try? await pickerItem.loadTransferable(type: Data.self) else {
                    return
                }
                let isGif = rawData.starts(with: [0x47, 0x49, 0x46, 0x38])
                let attachment: LocalPhotoAttachment
                if isGif, let img = UIImage(data: rawData) {
                    attachment = LocalPhotoAttachment(
                        previewImage: img,
                        uploadData: rawData,
                        fileExtension: "gif",
                        uploadState: .queued
                    )
                } else if let (preview, jpeg) = ImageCompressor.compressToJPEG(data: rawData) {
                    attachment = LocalPhotoAttachment(
                        previewImage: preview,
                        uploadData: jpeg,
                        fileExtension: "jpg",
                        uploadState: .queued
                    )
                } else {
                    return
                }

                await MainActor.run {
                    guard photoAttachments.count < maxPhotos else { return }
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        photoAttachments.append(attachment)
                    }
                    startPhotoUpload(id: attachment.id)
                }
            }
        }
    }

    private func addUIImage(_ image: UIImage) {
        guard photoAttachments.count < maxPhotos else {
            appState.showToast("最多 9 张图片", isError: true)
            return
        }
        guard let (preview, jpeg) = ImageCompressor.compressToJPEG(image: image) else { return }
        videoAttachment = nil
        let attachment = LocalPhotoAttachment(
            previewImage: preview,
            uploadData: jpeg,
            fileExtension: "jpg",
            uploadState: .queued
        )
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            photoAttachments.append(attachment)
        }
        startPhotoUpload(id: attachment.id)
    }

    private func startPhotoUpload(id: UUID) {
        guard let idx = photoAttachments.firstIndex(where: { $0.id == id }),
              let data = photoAttachments[idx].uploadData else { return }
        let ext = photoAttachments[idx].fileExtension
        photoAttachments[idx].uploadState = .uploading(0.08)

        Task {
            do {
                let remotePath = try await appState.api.uploadImageData(data, fileExtension: ext) { progress in
                    Task { @MainActor in
                        if let i = photoAttachments.firstIndex(where: { $0.id == id }) {
                            photoAttachments[i].uploadState = .uploading(progress)
                        }
                    }
                }
                if let i = photoAttachments.firstIndex(where: { $0.id == id }) {
                    photoAttachments[i].uploadState = .uploaded(remotePath)
                    autoSaveDraft()
                }
            } catch {
                if let i = photoAttachments.firstIndex(where: { $0.id == id }) {
                    photoAttachments[i].uploadState = .failed(error.localizedDescription)
                }
            }
        }
    }

    private func retryPhotoUpload(id: UUID) {
        startPhotoUpload(id: id)
    }

    private func processPickedVideo(_ item: PhotosPickerItem) {
        Haptics.light()
        Task {
            guard let picked = try? await item.loadTransferable(type: PickedMovieFile.self) else {
                appState.showToast("读取视频失败", isError: true)
                return
            }
            await attachAndUploadVideo(fileURL: picked.url)
        }
    }

    private func attachAndUploadVideo(fileURL: URL) async {
        let asset = AVURLAsset(url: fileURL)
        let durSec: Int
        if let cm = try? await asset.load(.duration) {
            let s = CMTimeGetSeconds(cm)
            durSec = (s.isFinite && s > 0) ? Int(round(s)) : 0
        } else {
            durSec = 0
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        var thumb: UIImage?
        let probeTimes: [CMTime] = [
            CMTime(seconds: 0.2, preferredTimescale: 600),
            .zero,
            CMTime(seconds: 1.0, preferredTimescale: 600)
        ]
        for t in probeTimes {
            if let generated = try? await generator.image(at: t) {
                thumb = UIImage(cgImage: generated.image)
                break
            }
        }

        let ext = fileURL.pathExtension.isEmpty ? "mp4" : fileURL.pathExtension.lowercased()
        let attachment = LocalVideoAttachment(
            localFileURL: fileURL,
            thumbnail: thumb,
            duration: durSec,
            fileExtension: ext,
            uploadState: .uploading(0.05)
        )

        photoAttachments.removeAll()
        withAnimation { videoAttachment = attachment }
        startVideoUpload(attachmentId: attachment.id, fileURL: fileURL, ext: ext)
    }

    private func startVideoUpload(attachmentId: UUID, fileURL: URL, ext: String) {
        Task {
            do {
                let remotePath = try await appState.api.uploadVideoFile(fileURL, fileExtension: ext) { progress in
                    Task { @MainActor in
                        if videoAttachment?.id == attachmentId {
                            videoAttachment?.uploadState = .uploading(progress)
                        }
                    }
                }
                if videoAttachment?.id == attachmentId {
                    videoAttachment?.uploadState = .uploaded(remotePath)
                    if let thumb = videoAttachment?.thumbnail,
                       let remoteURL = appState.api.resolveURL(remotePath) {
                        await VideoThumbnailCache.shared.store(thumb, for: remoteURL)
                    }
                    Haptics.success()
                    autoSaveDraft()
                }
            } catch {
                if videoAttachment?.id == attachmentId {
                    videoAttachment?.uploadState = .failed(error.localizedDescription)
                    Haptics.error()
                }
            }
        }
    }

    private func retryVideoUpload() {
        guard let v = videoAttachment, let url = v.localFileURL else { return }
        videoAttachment?.uploadState = .uploading(0.05)
        startVideoUpload(attachmentId: v.id, fileURL: url, ext: v.fileExtension)
    }

    private func handleCameraResult(_ result: CameraCaptureResult) {
        switch result {
        case let .photo(image):
            Haptics.medium()
            addUIImage(image)
        case let .video(url):
            Haptics.medium()
            Task { await attachAndUploadVideo(fileURL: url) }
        }
    }

    private func pasteClipboardImage() {
        guard let img = UIPasteboard.general.image else {
            hasClipboardImage = false
            return
        }
        Haptics.medium()
        addUIImage(img)
        hasClipboardImage = false
        appState.showToast("已粘贴剪贴板图片")
    }

    private func openComposerLightbox(at index: Int) {
        let items: [LightboxItem] = photoAttachments.compactMap { att in
            if let img = att.previewImage {
                return .local(id: att.id, image: img)
            } else if let path = att.uploadState.uploadedPath, let url = appState.api.resolveURL(path) {
                return .remote(url)
            }
            return nil
        }
        guard !items.isEmpty else { return }
        lightbox = LightboxPresentation(
            items: items,
            initialIndex: index,
            onDeleteAtIndex: { delIdx in
                guard delIdx >= 0, delIdx < photoAttachments.count else { return }
                photoAttachments.remove(at: delIdx)
                autoSaveDraft()
            }
        )
    }

    // MARK: - Draft & Publish

    private func autoSaveDraft() {
        let draft = MomentDraft(
            text: text,
            uploadedImagePaths: uploadedImagePaths,
            uploadedVideoPath: videoAttachment?.uploadState.uploadedPath,
            videoDuration: videoAttachment?.duration ?? 0,
            selectedSong: selectedSong,
            savedAt: Date()
        )
        DraftStore.save(draft)
        appState.hasSavedDraft = !draft.isEmpty
    }

    private func restoreDraftIfNeeded() {
        guard let draft = DraftStore.load() else { return }
        text = draft.text
        photoAttachments = draft.uploadedImagePaths.map { LocalPhotoAttachment.fromUploadedPath($0) }
        if let vPath = draft.uploadedVideoPath, !vPath.isEmpty {
            videoAttachment = LocalVideoAttachment(
                localFileURL: nil,
                thumbnail: nil,
                duration: draft.videoDuration,
                fileExtension: "mp4",
                uploadState: .uploaded(vPath)
            )
        }
        selectedSong = draft.selectedSong
        withAnimation { restoredDraftBadge = true }
    }

    private func clearAllContent() {
        text = ""
        photoAttachments.removeAll()
        videoAttachment = nil
        selectedSong = nil
        publishError = nil
    }

    private func handleCancel() {
        textFocused = false
        if hasContent {
            showDiscardDialog = true
        } else {
            DraftStore.clear()
            appState.hasSavedDraft = false
            dismiss()
        }
    }

    private func publish() {
        guard canPublish else { return }
        textFocused = false
        isPublishing = true
        publishError = nil
        Haptics.medium()

        let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let imgs = uploadedImagePaths
        let vidPath = videoAttachment?.uploadState.uploadedPath
        let vidDur = videoAttachment?.duration ?? 0
        let song = selectedSong

        Task {
            do {
                let created = try await appState.api.publishMoment(
                    text: cleanText,
                    images: imgs,
                    video: vidPath,
                    videoDuration: vidDur,
                    song: song
                )
                DraftStore.clear()
                appState.hasSavedDraft = false
                Haptics.success()
                onPublished(created)
                dismiss()
            } catch {
                Haptics.error()
                publishError = error.localizedDescription
            }
            isPublishing = false
        }
    }
}
