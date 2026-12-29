import AVFoundation
import Foundation
import Observation

/// Global native AVPlayer audio engine shared by Moments Feed & Song Picker.
/// Plays through the blog's `/api/music/stream?id=...` endpoint even when the iPhone silent switch is on.
@MainActor
@Observable
final class AudioPreviewPlayer {
    private(set) var currentSong: MomentSong?
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var errorMessage: String?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }

    func isPlayingSong(id: String) -> Bool {
        currentSong?.id == id && (isPlaying || isBuffering)
    }

    func toggle(song: MomentSong, streamURL: URL?) {
        if currentSong?.id == song.id, let player {
            if isPlaying || isBuffering {
                player.pause()
                isPlaying = false
                isBuffering = false
            } else {
                configureAudioSession()
                player.play()
                isPlaying = true
            }
            Haptics.light()
            return
        }

        guard let streamURL else {
            errorMessage = "无法解析音频地址"
            return
        }

        play(song: song, url: streamURL)
    }

    func play(song: MomentSong, url: URL) {
        stop(clearSong: false)
        configureAudioSession()

        currentSong = song
        isBuffering = true
        isPlaying = true
        currentTime = 0
        duration = 0
        errorMessage = nil

        let item = AVPlayerItem(url: url)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.automaticallyWaitsToMinimizeStalling = true
        self.player = avPlayer

        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self, let activePlayer = self.player else { return }
                let secs = CMTimeGetSeconds(time)
                if secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                }
                if let itemDur = activePlayer.currentItem?.duration {
                    let durSecs = CMTimeGetSeconds(itemDur)
                    if durSecs.isFinite && durSecs > 0 {
                        self.duration = durSecs
                    }
                }
                switch activePlayer.timeControlStatus {
                case .playing:
                    self.isBuffering = false
                    self.isPlaying = true
                case .waitingToPlayAtSpecifiedRate:
                    self.isBuffering = true
                case .paused:
                    self.isBuffering = false
                    self.isPlaying = false
                @unknown default:
                    break
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.isPlaying = false
                self?.isBuffering = false
                self?.currentTime = 0
                self?.player?.seek(to: .zero)
            }
        }

        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.errorMessage = "这首歌暂时无法试听"
                self?.stop(clearSong: true)
            }
        }

        avPlayer.play()
        Haptics.light()
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying || isBuffering {
            player.pause()
            isPlaying = false
            isBuffering = false
        } else {
            configureAudioSession()
            player.play()
            isPlaying = true
        }
        Haptics.light()
    }

    func seek(to fraction: Double) {
        guard let player, duration > 0 else { return }
        let target = CMTime(seconds: duration * min(max(fraction, 0), 1), preferredTimescale: 600)
        player.seek(to: target)
    }

    func stop(clearSong: Bool = true) {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        endObserver = nil
        failObserver = nil

        player?.pause()
        player = nil
        isPlaying = false
        isBuffering = false
        currentTime = 0
        duration = 0
        if clearSong {
            currentSong = nil
        }
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            // Non-fatal on simulator
        }
    }
}
