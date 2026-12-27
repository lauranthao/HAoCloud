import Foundation
import AVFoundation
import MediaPlayer
import UIKit

@MainActor
final class Player: ObservableObject {
    @Published var queue: [Song] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying = false
    @Published var isLoading = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var mode: PlayMode = .sequential
    @Published var lyrics: [LyricLine] = []
    @Published var notice: String?
    @Published var skippedInvisibleCount = 0
    @Published var volume: Float = 1

    private let api: APIClient
    private var avPlayer: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?

    var currentSong: Song? {
        guard queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
    }

    init(api: APIClient) {
        self.api = api
        configureAudioSession()
        configureRemoteCommands()
    }

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            notice = "音频会话启动失败：\(error.localizedDescription)"
        }
    }

    // 队列只收 visible 的歌；不可播的计数并说明。
    func play(songs: [Song], startAt index: Int) {
        let playable = songs.filter(\.visible)
        skippedInvisibleCount = songs.count - playable.count
        guard !playable.isEmpty else {
            notice = "这些歌官方都标记为不可播（visible=false），没有可播放的歌曲。"
            return
        }
        if skippedInvisibleCount > 0 {
            notice = "已跳过 \(skippedInvisibleCount) 首官方标记不可播的歌。"
        }
        queue = playable
        let startSong = songs.indices.contains(index) ? songs[index] : playable[0]
        currentIndex = playable.firstIndex(of: startSong) ?? 0
        loadCurrent(autoplay: true)
    }

    func playSingle(_ song: Song) {
        play(songs: [song], startAt: 0)
    }

    private func loadCurrent(autoplay: Bool) {
        guard let song = currentSong else { return }
        loadTask?.cancel()
        isLoading = true
        lyrics = []
        currentTime = 0
        duration = Double(song.durationMs) / 1000
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let url = try await api.playURL(song: song)
                if Task.isCancelled { return }
                startPlayback(url: url, song: song, autoplay: autoplay)
                lyrics = (try? await api.lyric(song: song)) ?? []
            } catch {
                if Task.isCancelled { return }
                isLoading = false
                isPlaying = false
                notice = "《\(song.name)》播放失败：\(error.localizedDescription)"
            }
        }
    }

    func retryCurrent() {
        loadCurrent(autoplay: true)
    }

    private func startPlayback(url: URL, song: Song, autoplay: Bool) {
        removeObservers()
        let item = AVPlayerItem(url: url)
        if let avPlayer {
            avPlayer.replaceCurrentItem(with: item)
        } else {
            avPlayer = AVPlayer(playerItem: item)
            avPlayer?.volume = volume
        }
        guard let avPlayer else { return }
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                currentTime = time.seconds.isFinite ? time.seconds : 0
                if let itemDuration = avPlayer.currentItem?.duration.seconds,
                   itemDuration.isFinite, itemDuration > 0 {
                    duration = itemDuration
                }
                updateNowPlaying()
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleTrackEnded() }
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                isPlaying = false
                isLoading = false
                notice = "播放中断，可以点重试或切下一首。"
            }
        }
        isLoading = false
        if autoplay {
            avPlayer.play()
            isPlaying = true
        }
        updateNowPlaying()
        loadArtwork(song: song)
    }

    private func removeObservers() {
        if let timeObserver, let avPlayer {
            avPlayer.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        endObserver = nil
        failObserver = nil
    }

    func togglePlay() {
        guard let avPlayer, currentSong != nil else { return }
        if isPlaying {
            avPlayer.pause()
            isPlaying = false
        } else {
            configureAudioSession()
            avPlayer.play()
            isPlaying = true
        }
        updateNowPlaying()
    }

    func next(manual: Bool = true) {
        guard !queue.isEmpty else { return }
        if mode == .repeatOne && !manual {
            seek(to: 0)
            avPlayer?.play()
            isPlaying = true
            return
        }
        if mode == .shuffle && queue.count > 1 {
            var nextIndex = currentIndex
            while nextIndex == currentIndex {
                nextIndex = Int.random(in: queue.indices)
            }
            currentIndex = nextIndex
        } else {
            currentIndex = (currentIndex + 1) % queue.count
        }
        loadCurrent(autoplay: true)
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        currentIndex = (currentIndex - 1 + queue.count) % queue.count
        loadCurrent(autoplay: true)
    }

    private func handleTrackEnded() {
        next(manual: false)
    }

    func seek(to seconds: Double) {
        let target = max(0, min(seconds, duration > 0 ? duration : seconds))
        avPlayer?.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        currentTime = target
        updateNowPlaying()
    }

    func cycleMode() {
        mode = mode.next
        notice = mode.rawValue
    }

    // MARK: - 锁屏与远程控制

    private var artwork: MPMediaItemArtwork?

    private func loadArtwork(song: Song) {
        artwork = nil
        guard let url = URL(string: song.coverURL), !song.coverURL.isEmpty else { return }
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { return }
            await MainActor.run { [weak self] in
                self?.artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
                self?.updateNowPlaying()
            }
        }
    }

    private func updateNowPlaying() {
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.artists,
            MPMediaItemPropertyAlbumTitle: song.albumName,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                if self?.isPlaying == false { self?.togglePlay() }
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                if self?.isPlaying == true { self?.togglePlay() }
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlay() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            Task { @MainActor [weak self] in self?.seek(to: position) }
            return .success
        }
    }
}

extension Player {
    func setVolume(_ value: Float) {
        volume = value
        avPlayer?.volume = value
    }
}
