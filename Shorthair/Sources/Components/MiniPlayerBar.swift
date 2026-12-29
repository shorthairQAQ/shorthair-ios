import SwiftUI

/// Floating frosted-glass music bar echoing shorthair blog's bottom player bar.
/// Appears automatically whenever a moment song or picker preview is active.
struct MiniPlayerBar: View {
    @Environment(\.colorScheme) private var colorScheme
    var audioPlayer: AudioPreviewPlayer
    var api: BlogAPIClient

    var body: some View {
        if let song = audioPlayer.currentSong {
            let p = BlogPalette.forScheme(colorScheme)
            HStack(spacing: 11) {
                // Album cover
                CachedAsyncImage(url: api.coverURL(forSongId: song.id)) {
                    ZStack {
                        p.primaryGradient
                        Image(systemName: "music.note")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 38, height: 38)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(song.displayTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                        .lineLimit(1)
                    Text(song.artist.isEmpty ? "正在试听" : song.artist)
                        .font(.system(size: 11.5))
                        .foregroundStyle(p.inkMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button {
                    audioPlayer.togglePlayPause()
                } label: {
                    ZStack {
                        Circle()
                            .fill(p.sakuraSoft)
                            .frame(width: 34, height: 34)
                        if audioPlayer.isBuffering {
                            ProgressView()
                                .controlSize(.small)
                                .tint(p.rose)
                        } else {
                            Image(systemName: audioPlayer.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(p.rose)
                        }
                    }
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.light()
                    audioPlayer.stop(clearSong: true)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.inkMuted)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(p.cardBorder, lineWidth: 1)
                        )
                    // Hairline progress indicator along bottom edge
                    GeometryReader { geo in
                        Rectangle()
                            .fill(p.primaryGradient)
                            .frame(width: geo.size.width * audioPlayer.progress, height: 2)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            )
            .shadow(color: p.shadowColor, radius: 12, x: 0, y: 4)
            .padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
