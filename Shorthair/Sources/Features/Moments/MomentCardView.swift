import SwiftUI
import UIKit

/// Blog stationery paper-card representation of a Moment.
/// Mirrors `style.css` (.moments-page .moment-card): 16pt corner radius, subtle border,
/// generous 16.5pt body text, adaptive 1/2/3-col photo grid, playable music card & comment preview.
struct MomentCardView: View {
    @Environment(\.colorScheme) private var colorScheme

    let moment: Moment
    let siteComments: [SiteMomentComment]
    let avatarURL: URL?
    let api: BlogAPIClient
    let audioPlayer: AudioPreviewPlayer
    let onTapPhoto: ([URL], Int) -> Void
    let onTapDetail: () -> Void
    let onDelete: () -> Void

    private var photoURLs: [URL] {
        moment.photoPaths.compactMap { api.resolveURL($0) }
    }

    private var totalCommentsCount: Int {
        siteComments.count + moment.comments.count
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(alignment: .leading, spacing: 12) {
            // Header: Avatar + Author + Time + Quick Menu
            HStack(spacing: 11) {
                CachedAsyncImage(url: avatarURL) {
                    Image("AvatarDefault")
                        .resizable()
                        .scaledToFill()
                }
                .frame(width: 40, height: 40)
                .clipShape(Circle())
                .overlay(Circle().stroke(p.cardBorder, lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text("shorthair")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(p.ink)
                    HStack(spacing: 6) {
                        Text(DateFormatters.relativeMomentString(from: moment.createdDate))
                            .font(.system(size: 12))
                            .foregroundStyle(p.inkMuted)
                        if !mediaSummaryTags.isEmpty {
                            Text("· \(mediaSummaryTags)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(p.lavender)
                        }
                    }
                }

                Spacer()

                Menu {
                    Button {
                        onTapDetail()
                    } label: {
                        Label("查看详情", systemImage: "doc.text.magnifyingglass")
                    }
                    if !moment.text.isEmpty {
                        Button {
                            UIPasteboard.general.string = moment.text
                            Haptics.light()
                        } label: {
                            Label("复制文字", systemImage: "doc.on.doc")
                        }
                    }
                    Divider()
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Label("删除说说", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(p.inkMuted)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
            }

            // Body Text
            if !moment.text.isEmpty {
                Text(moment.text)
                    .font(.system(size: 16.5))
                    .foregroundStyle(p.ink)
                    .lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // Shared Song Card
            if let song = moment.song {
                momentSongCard(song: song, p: p)
            }

            // Video Block
            if let videoPath = moment.playableVideoPath, api.resolveURL(videoPath) != nil {
                videoCard(isArchivedMissing: false, p: p)
            } else if moment.isVideo {
                videoCard(isArchivedMissing: true, p: p)
            }

            // Photo Grid (1 large / 2x2 / 3x3 matching moments.js)
            if !photoURLs.isEmpty && !moment.isVideo {
                photoGrid(urls: photoURLs, p: p)
            }

            // Comment Preview (up to 3 items)
            if totalCommentsCount > 0 {
                commentPreview(p: p)
            }
        }
        .blogPaperCard(cornerRadius: 16, padding: 16)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            onTapDetail()
        }
    }

    private var mediaSummaryTags: String {
        var tags: [String] = []
        if moment.song != nil { tags.append("歌曲") }
        if moment.playableVideoPath != nil || moment.isVideo { tags.append("视频") }
        if !photoURLs.isEmpty && !moment.isVideo { tags.append("\(photoURLs.count) 图") }
        return tags.joined(separator: " / ")
    }

    @ViewBuilder
    private func momentSongCard(song: MomentSong, p: BlogPalette) -> some View {
        let isPlaying = audioPlayer.isPlayingSong(id: song.id)
        let coverURL = song.cover.isEmpty
            ? api.coverURL(forSongId: song.id)
            : (api.resolveURL(song.cover) ?? api.coverURL(forSongId: song.id))

        Button {
            audioPlayer.toggle(song: song, streamURL: api.streamURL(forSongId: song.id))
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    CachedAsyncImage(url: coverURL) {
                        ZStack {
                            p.primaryGradient
                            Text("♪")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    Circle()
                        .fill(Color.black.opacity(isPlaying ? 0.52 : 0.34))
                        .frame(width: 26, height: 26)
                        .overlay {
                            if isPlaying && audioPlayer.isBuffering {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(.white)
                            } else {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(song.displayTitle)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(isPlaying ? p.rose : p.ink)
                        .lineLimit(1)
                    if !song.artist.isEmpty {
                        Text(song.artist)
                            .font(.system(size: 12.5))
                            .foregroundStyle(p.inkMuted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                Image(systemName: isPlaying ? "waveform" : "music.note")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isPlaying ? p.rose : p.inkMuted.opacity(0.65))
                    .symbolEffect(.variableColor.iterative, isActive: isPlaying)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(p.cardSubBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(isPlaying ? p.sakura.opacity(0.75) : p.cardBorder, lineWidth: isPlaying ? 1.4 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func videoCard(isArchivedMissing: Bool, p: BlogPalette) -> some View {
        let durText: String = {
            if moment.isLivePhoto { return "动图" }
            if moment.videoDuration > 0 {
                return String(format: "%d:%02d", moment.videoDuration / 60, moment.videoDuration % 60)
            }
            return "视频"
        }()

        ZStack {
            if let coverURL = photoURLs.first {
                CachedAsyncImage(url: coverURL, contentMode: .fill) {
                    Rectangle().fill(p.cardSubBg)
                }
                .frame(height: 195)
                .clipped()
            } else {
                Rectangle()
                    .fill(p.cardSubBg)
                    .frame(height: 120)
            }

            HStack(spacing: 6) {
                Image(systemName: "play.fill")
                    .font(.system(size: 12))
                Text(isArchivedMissing ? "\(durText) · 原文件未归档" : "播放视频 · \(durText)")
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.62)))
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func photoGrid(urls: [URL], p: BlogPalette) -> some View {
        if urls.count == 1, let single = urls.first {
            Button {
                onTapPhoto(urls, 0)
            } label: {
                CachedAsyncImage(url: single, contentMode: .fill) {
                    Rectangle()
                        .fill(p.cardSubBg)
                        .overlay(ProgressView().controlSize(.small))
                }
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        } else {
            let cols = urls.count <= 4 ? 2 : 3
            let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 5), count: cols)
            LazyVGrid(columns: gridColumns, spacing: 5) {
                ForEach(Array(urls.enumerated()), id: \.offset) { idx, url in
                    Button {
                        onTapPhoto(urls, idx)
                    } label: {
                        Color.clear
                            .aspectRatio(1, contentMode: .fit)
                            .overlay {
                                CachedAsyncImage(url: url, contentMode: .fill) {
                                    Rectangle().fill(p.cardSubBg)
                                }
                            }
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func commentPreview(p: BlogPalette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider().overlay(p.hairline)

            HStack {
                Text("评论 \(totalCommentsCount)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(p.inkMuted)
                    .tracking(0.6)
                Spacer()
                if totalCommentsCount > 3 {
                    Text("查看全部 ›")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(p.lavender)
                }
            }
            .padding(.top, 2)

            ForEach(siteComments.prefix(3)) { c in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(c.userName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("现在")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(p.rose)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(p.sakuraSoft))
                    Text(c.text)
                        .font(.system(size: 13))
                        .foregroundStyle(p.inkSecondary)
                        .lineLimit(2)
                }
            }

            let remaining = max(0, 3 - siteComments.count)
            ForEach(moment.comments.prefix(remaining)) { c in
                (
                    Text(c.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(p.ink)
                    + Text("：")
                        .font(.system(size: 13))
                        .foregroundColor(p.inkMuted)
                    + Text(c.text)
                        .font(.system(size: 13))
                        .foregroundColor(p.inkSecondary)
                )
                .lineLimit(2)
            }
        }
    }
}
