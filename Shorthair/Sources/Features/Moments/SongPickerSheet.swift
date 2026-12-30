import SwiftUI
import UIKit

/// Native iOS Song Picker matching admin-moments.js:
/// - Mode 1: 搜网易云曲库 (keyword, artist, NetEase share URL, or numeric song ID)
/// - Mode 2: 从我的歌单选 (`/api/data/songs`)
/// - Inline AVPlayer audition (`/api/music/stream?id=...`)
struct SongPickerSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let api: BlogAPIClient
    let audioPlayer: AudioPreviewPlayer
    let selectedSong: MomentSong?
    let onSelect: (MomentSong) -> Void

    enum PickerMode: String, CaseIterable, Identifiable {
        case search = "搜网易云曲库"
        case playlist = "从我的歌单选"
        var id: String { rawValue }
    }

    @State private var mode: PickerMode = .search
    @State private var query = ""
    @State private var searchResults: [SongSearchItem] = []
    @State private var playlistSongs: [PlaylistSong] = []
    @State private var isSearching = false
    @State private var isLoadingPlaylist = false
    @State private var statusMessage: String?
    @State private var clipboardSongId: String?
    @FocusState private var searchFocused: Bool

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
                    Text("分享一首歌")
                        .font(BlogFont.serif(17.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                }
            )

            VStack(spacing: 12) {
                Picker("选歌方式", selection: $mode) {
                    ForEach(PickerMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 10)

                if mode == .search {
                    searchBar(p: p)
                }

                contentList(p: p)
            }
        }
        .background {
            BlogBackgroundView(snowfallEnabled: false)
        }
        .onChange(of: mode) { _, newMode in
            if newMode == .playlist && playlistSongs.isEmpty {
                loadPlaylist()
            }
        }
        .onAppear {
            detectClipboardSongLink()
            if mode == .search {
                searchFocused = true
            }
        }
    }

    @ViewBuilder
    private func searchBar(p: BlogPalette) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(p.inkMuted)
                    TextField("歌名 / 歌手 / 网易云链接或 ID", text: $query)
                        .font(.system(size: 14.5))
                        .submitLabel(.search)
                        .focused($searchFocused)
                        .onSubmit { runSearch() }
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(p.inkMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(p.cardBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(p.cardBorder, lineWidth: 1)
                        )
                )

                Button {
                    runSearch()
                } label: {
                    Text("搜索")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(p.roseButtonGradient)
                        )
                }
                .disabled(isSearching || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            if let clipId = clipboardSongId {
                Button {
                    query = clipId
                    clipboardSongId = nil
                    runSearch()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 12))
                        Text("检测到剪贴板网易云歌曲 ID：\(clipId)，点此直达")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(p.rose)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(p.sakuraSoft))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func contentList(p: BlogPalette) -> some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if mode == .search {
                    if isSearching {
                        ProgressView("正在搜索网易云曲库…")
                            .padding(.top, 52)
                            .foregroundStyle(p.inkMuted)
                    } else if let statusMessage, searchResults.isEmpty {
                        emptyPlaceholder(text: statusMessage, icon: "music.note.list", p: p)
                    } else if searchResults.isEmpty {
                        emptyPlaceholder(text: "输入歌名、歌手，或粘贴网易云分享链接搜索", icon: "sparkles", p: p)
                    } else {
                        ForEach(searchResults) { item in
                            songRow(
                                id: item.id,
                                title: item.name.isEmpty ? "网易云歌曲 \(item.id)" : item.name,
                                subtitle: [item.artist, item.album, item.durationFormatted]
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · "),
                                coverURL: URL(string: item.cover) ?? api.coverURL(forSongId: item.id),
                                momentSong: item.toMomentSong(),
                                p: p
                            )
                        }
                    }
                } else {
                    if isLoadingPlaylist {
                        ProgressView("正在加载我的歌单…")
                            .padding(.top, 52)
                            .foregroundStyle(p.inkMuted)
                    } else if playlistSongs.isEmpty {
                        emptyPlaceholder(text: "歌单里暂时没有歌曲，切到「搜网易云曲库」搜一首吧", icon: "music.note", p: p)
                    } else {
                        ForEach(playlistSongs) { item in
                            let parsed = item.parsedTitleAndArtist
                            let songObj = MomentSong(
                                id: item.id,
                                title: parsed.title,
                                artist: parsed.artist,
                                cover: "/api/music/cover?id=\(item.id)"
                            )
                            songRow(
                                id: item.id,
                                title: parsed.title,
                                subtitle: parsed.artist.isEmpty ? "ID: \(item.id)" : parsed.artist,
                                coverURL: api.coverURL(forSongId: item.id),
                                momentSong: songObj,
                                p: p,
                                enrichFromDetail: true
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func songRow(
        id: String,
        title: String,
        subtitle: String,
        coverURL: URL?,
        momentSong: MomentSong,
        p: BlogPalette,
        enrichFromDetail: Bool = false
    ) -> some View {
        let isPicked = selectedSong?.id == id
        let isPlayingThis = audioPlayer.isPlayingSong(id: id)

        return HStack(spacing: 12) {
            CachedAsyncImage(url: coverURL) {
                ZStack {
                    p.primaryGradient
                    Image(systemName: "music.note")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.ink)
                    .lineLimit(1)
                Text(subtitle.isEmpty ? "ID: \(id)" : subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(p.inkMuted)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            // Audition button
            Button {
                audioPlayer.toggle(song: momentSong, streamURL: api.streamURL(forSongId: id))
            } label: {
                ZStack {
                    Circle()
                        .fill(isPlayingThis ? p.rose.opacity(0.18) : p.cardSubBg)
                        .frame(width: 34, height: 34)
                    if isPlayingThis && audioPlayer.isBuffering {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(p.rose)
                    } else {
                        Image(systemName: isPlayingThis ? "stop.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(isPlayingThis ? p.rose : p.inkSecondary)
                    }
                }
            }
            .buttonStyle(.plain)

            // Select button
            Button {
                Haptics.medium()
                onSelect(momentSong)
                if enrichFromDetail {
                    Task {
                        if let detail = try? await api.lookupSong(id: id) {
                            onSelect(detail.toMomentSong())
                        }
                    }
                }
                dismiss()
            } label: {
                Text(isPicked ? "已选" : "选择")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isPicked ? p.inkMuted : .white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(
                        Capsule().fill(isPicked ? AnyShapeStyle(p.cardSubBg) : AnyShapeStyle(p.roseButtonGradient))
                    )
            }
            .disabled(isPicked)
            .buttonStyle(.plain)
        }
        .blogPaperCard(cornerRadius: 14, padding: 11)
    }

    private func emptyPlaceholder(text: String, icon: String, p: BlogPalette) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(p.inkMuted.opacity(0.7))
            Text(text)
                .font(.system(size: 13.5))
                .foregroundStyle(p.inkMuted)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 60)
        .padding(.horizontal, 28)
    }

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchFocused = false
        isSearching = true
        statusMessage = nil

        Task {
            do {
                let list = try await api.searchMusic(query: q, limit: 15)
                searchResults = list
                if list.isEmpty {
                    statusMessage = "没搜到相关歌曲，换个关键词试试"
                }
            } catch {
                searchResults = []
                statusMessage = error.localizedDescription
            }
            isSearching = false
        }
    }

    private func loadPlaylist() {
        guard !isLoadingPlaylist else { return }
        isLoadingPlaylist = true
        Task {
            if let list = try? await api.fetchPlaylist() {
                playlistSongs = list
            }
            isLoadingPlaylist = false
        }
    }

    private func detectClipboardSongLink() {
        guard UIPasteboard.general.hasStrings,
              let text = UIPasteboard.general.string,
              text.contains("music.163.com") || text.contains("163cn.tv") || (text.count >= 5 && text.count <= 14 && text.allSatisfy(\.isNumber)),
              let id = BlogAPIClient.extractSongId(from: text)
        else {
            return
        }
        clipboardSongId = id
    }
}
