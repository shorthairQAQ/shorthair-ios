import AVFoundation
import AVKit
import SwiftUI

struct MomentDetailSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let moment: Moment
    let siteComments: [SiteMomentComment]
    let avatarURL: URL?
    let api: BlogAPIClient
    let audioPlayer: AudioPreviewPlayer
    let onDelete: () -> Void

    @State private var lightbox: LightboxPresentation?
    @State private var confirmDelete = false
    @State private var videoPlayer: AVPlayer?

    private var photoURLs: [URL] {
        moment.photoPaths.compactMap { api.resolveURL($0) }
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(spacing: 0) {
            BlogTopBar(
                leading: {
                    Button {
                        dismiss()
                    } label: {
                        Text("关闭")
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(p.inkSecondary)
                            .frame(minWidth: 44, minHeight: 36, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                },
                center: {
                    Text("说说详情")
                        .font(BlogFont.serif(17.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                },
                trailing: {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(p.danger)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Author + Full Timestamp
                    HStack(spacing: 12) {
                        CachedAsyncImage(url: avatarURL) {
                            Image("AvatarDefault").resizable().scaledToFill()
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(p.cardBorder, lineWidth: 1))

                        VStack(alignment: .leading, spacing: 2) {
                            Text("shorthair")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(p.ink)
                            Text(DateFormatters.momentFull.string(from: moment.createdDate))
                                .font(.system(size: 12.5))
                                .foregroundStyle(p.inkMuted)
                        }
                        Spacer()
                    }

                    if !moment.text.isEmpty {
                        Text(moment.text)
                            .font(.system(size: 17))
                            .foregroundStyle(p.ink)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                    }

                    // Song Playback Card
                    if let song = moment.song {
                        let isPlaying = audioPlayer.isPlayingSong(id: song.id)
                        let coverURL = song.cover.isEmpty
                            ? api.coverURL(forSongId: song.id)
                            : (api.resolveURL(song.cover) ?? api.coverURL(forSongId: song.id))

                        Button {
                            audioPlayer.toggle(song: song, streamURL: api.streamURL(forSongId: song.id))
                        } label: {
                            HStack(spacing: 12) {
                                CachedAsyncImage(url: coverURL) {
                                    ZStack {
                                        p.primaryGradient
                                        Text("♪").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 54, height: 54)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(song.displayTitle)
                                        .font(.system(size: 15.5, weight: .semibold))
                                        .foregroundStyle(isPlaying ? p.rose : p.ink)
                                    Text(song.artist.isEmpty ? "网易云歌曲 \(song.id)" : song.artist)
                                        .font(.system(size: 13))
                                        .foregroundStyle(p.inkMuted)
                                }
                                Spacer()
                                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 32))
                                    .foregroundStyle(p.rose)
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(p.cardSubBg)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(p.sakura.opacity(0.45), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Playable Video Player
                    if let vPath = moment.playableVideoPath, let vURL = api.resolveURL(vPath) {
                        ZStack {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: 240)
                                .overlay {
                                    VideoThumbnailView(url: vURL)
                                }
                                .clipped()

                            if let player = videoPlayer {
                                VideoPlayer(player: player)
                                    .frame(height: 240)
                            }
                        }
                        .frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .onAppear {
                            if audioPlayer.isPlaying {
                                audioPlayer.togglePlayPause()
                            }
                            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
                            try? AVAudioSession.sharedInstance().setActive(true)
                            if videoPlayer == nil {
                                videoPlayer = AVPlayer(url: vURL)
                            }
                        }
                        .onDisappear {
                            videoPlayer?.pause()
                        }
                    }

                    // Full Photos List
                    if !photoURLs.isEmpty {
                        VStack(spacing: 10) {
                            ForEach(Array(photoURLs.enumerated()), id: \.offset) { idx, url in
                                Button {
                                    lightbox = LightboxPresentation(
                                        items: photoURLs.map { .remote($0) },
                                        initialIndex: idx
                                    )
                                } label: {
                                    CachedAsyncImage(url: url, contentMode: .fit) {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(p.cardSubBg)
                                            .frame(height: 200)
                                            .overlay(ProgressView())
                                    }
                                    .frame(maxWidth: .infinity)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Comments Section
                    if !moment.comments.isEmpty || !siteComments.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Divider().overlay(p.hairline)

                            if !moment.comments.isEmpty {
                                Text("来自 QQ 空间 · \(moment.comments.count)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(p.inkMuted)
                                    .tracking(0.6)

                                ForEach(moment.comments) { comment in
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(alignment: .firstTextBaseline) {
                                            Text(comment.name)
                                                .font(.system(size: 13.5, weight: .semibold))
                                                .foregroundStyle(p.ink)
                                            Spacer()
                                            if let ts = comment.time {
                                                Text(DateFormatters.commentDate.string(from: Date(timeIntervalSince1970: ts / 1000.0)))
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(p.inkMuted)
                                            }
                                        }
                                        Text(comment.text)
                                            .font(.system(size: 14))
                                            .foregroundStyle(p.inkSecondary)

                                        if !comment.replies.isEmpty {
                                            VStack(alignment: .leading, spacing: 4) {
                                                ForEach(comment.replies) { reply in
                                                    (
                                                        Text("↳ ")
                                                            .foregroundColor(p.lavender)
                                                        + Text(reply.name)
                                                            .font(.system(size: 13, weight: .semibold))
                                                            .foregroundColor(p.inkSecondary)
                                                        + Text("：\(reply.text)")
                                                            .font(.system(size: 13))
                                                            .foregroundColor(p.inkMuted)
                                                    )
                                                }
                                            }
                                            .padding(.leading, 14)
                                            .padding(.top, 2)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            }

                            if !siteComments.isEmpty {
                                Text("站内评论 · \(siteComments.count)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(p.rose)
                                    .tracking(0.6)
                                    .padding(.top, moment.comments.isEmpty ? 0 : 6)

                                ForEach(siteComments) { c in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(c.userName)
                                                .font(.system(size: 13.5, weight: .semibold))
                                                .foregroundStyle(p.ink)
                                            Text("现在")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(p.rose)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 1)
                                                .background(Capsule().fill(p.sakuraSoft))
                                            Spacer()
                                            Text(DateFormatters.commentDate.string(from: Date(timeIntervalSince1970: c.createdAt / 1000.0)))
                                                .font(.system(size: 11))
                                                .foregroundStyle(p.inkMuted)
                                        }
                                        Text(c.text)
                                            .font(.system(size: 14))
                                            .foregroundStyle(p.inkSecondary)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }
                    }
                }
                .blogPaperCard(cornerRadius: 18, padding: 18)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .background {
            BlogBackgroundView(snowfallEnabled: false)
        }
        .fullScreenCover(item: $lightbox) { pres in
            MediaLightboxView(presentation: pres)
        }
        .confirmationDialog("确定删除这条说说？", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("删除说说", role: .destructive) {
                onDelete()
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后不可恢复，前台博客说说页也会同步移除。")
        }
    }
}
