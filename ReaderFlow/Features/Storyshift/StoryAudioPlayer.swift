import AVFoundation
import MediaPlayer
import Observation

@MainActor
@Observable
final class StoryAudioPlayer {
    let player = AVPlayer()
    private(set) var story: CatalogStory?
    private(set) var chapter: StoryManifest.Chapter?
    private(set) var position = 0.0
    private(set) var playing = false
    private(set) var speed: Float = 1
    private(set) var error: String?
    private(set) var videoOwnsAudio = false
    private var library: StoryLibraryState?
    private var mediaTask: Task<Void, Never>?
    private var sleepTask: Task<Void, Never>?
    private var lastSaved = -1.0
    private var seeking = false
    private var commandsInstalled = false
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var timeObserver: Any?
    private var seeksToResume = false
    private var seekID = UUID()
    private var sessionTask: Task<Void, Never>?
    private var routeTask: Task<Void, Never>?
    private var sleepAtChapterEnd = false

    isolated deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        for (command, target) in commandTargets {
            command.removeTarget(target)
        }
        mediaTask?.cancel()
        sleepTask?.cancel()
        sessionTask?.cancel()
        routeTask?.cancel()
    }

    func connect(to library: StoryLibraryState) {
        self.library = library
        guard !commandsInstalled else { return }
        if let stored = UserDefaults.standard.object(forKey: "storyshift.audioSpeed") as? NSNumber,
           (0.75...2.5).contains(stored.floatValue) {
            speed = stored.floatValue
        }
        commandsInstalled = true
        let center = MPRemoteCommandCenter.shared()
        commandTargets.append((center.playCommand, center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }))
        commandTargets.append((center.pauseCommand, center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }))
        commandTargets.append((center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle() }
            return .success
        }))
        center.skipForwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.preferredIntervals = [15]
        commandTargets.append((center.skipForwardCommand, center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(15) }
            return .success
        }))
        commandTargets.append((center.skipBackwardCommand, center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.skip(-15) }
            return .success
        }))
        commandTargets.append((center.nextTrackCommand, center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.moveChapter(1) }
            return .success
        }))
        commandTargets.append((center.previousTrackCommand, center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.moveChapter(-1) }
            return .success
        }))
        commandTargets.append((center.changePlaybackPositionCommand, center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let seconds = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: seconds) }
            return .success
        }))
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.updatePosition() }
        }
        updateCommands()
        let notifications = NotificationCenter.default
        sessionTask = Task { [weak self] in
            for await type in notifications.notifications(named: AVAudioSession.interruptionNotification)
                .compactMap({ $0.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt }) {
                if type == AVAudioSession.InterruptionType.began.rawValue { self?.pause() }
            }
        }
        routeTask = Task { [weak self] in
            for await reason in notifications.notifications(named: AVAudioSession.routeChangeNotification)
                .compactMap({ $0.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt }) {
                if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { self?.pause() }
            }
        }
    }

    func start(_ story: CatalogStory, chapter: StoryManifest.Chapter, at seconds: Double = 0) {
        guard story.canPlay(chapter) else { return }
        do {
            let url = try story.asset(chapter.audioPath)
            pause()
            self.story = story
            self.chapter = chapter
            position = min(max(seconds, 0), chapter.durationSec)
            lastSaved = -1
            error = nil
            videoOwnsAudio = false
            let item = AVPlayerItem(url: url)
            player.replaceCurrentItem(with: item)
            observeItem()
            seek(to: position, resumeAfterSeek: true)
            updateCommands()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func resume() {
        guard chapter != nil, !videoOwnsAudio else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            player.rate = speed
            playing = true
            updateNowPlaying()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func pause() {
        player.pause()
        seeksToResume = false
        playing = false
        flush()
        updateNowPlaying()
    }

    func takeVideoAudio() -> Bool {
        pause()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
            videoOwnsAudio = true
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            updateCommands()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func releaseVideoAudio() {
        guard videoOwnsAudio else { return }
        videoOwnsAudio = false
        updateNowPlaying()
        updateCommands()
    }

    func toggle() { playing ? pause() : resume() }
    func skip(_ seconds: Double) { seek(to: position + seconds) }

    func setSpeed(_ value: Float) {
        speed = value
        UserDefaults.standard.set(value, forKey: "storyshift.audioSpeed")
        if playing { player.rate = value }
        updateNowPlaying()
    }

    func setSleepTimer(minutes: Int?, endOfChapter: Bool = false) {
        sleepTask?.cancel()
        sleepTask = nil
        sleepAtChapterEnd = endOfChapter
        guard let minutes else { return }
        sleepTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(minutes * 60))
                self?.pause()
            } catch {}
        }
    }

    func moveChapter(_ offset: Int) {
        guard let story, let chapter,
              let index = story.chapters.firstIndex(of: chapter),
              story.chapters.indices.contains(index + offset) else { return }
        let next = story.chapters[index + offset]
        guard story.canPlay(next) else {
            pause()
            return
        }
        start(story, chapter: next)
    }

    func seek(to seconds: Double, resumeAfterSeek: Bool = false) {
        guard let chapter, let item = player.currentItem, seconds.isFinite else { return }
        let target = min(max(seconds, 0), chapter.durationSec)
        position = target
        seeking = true
        seeksToResume = resumeAfterSeek || seeksToResume
        let id = UUID()
        seekID = id
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) {
            [weak self] finished in
            Task { @MainActor in
                guard let self, self.seekID == id, self.player.currentItem === item else { return }
                self.seeking = false
                if finished {
                    self.flush()
                    if self.seeksToResume { self.resume() }
                }
                self.seeksToResume = false
                self.updateNowPlaying()
            }
        }
    }

    func flush() {
        guard let library, let story, let chapter else { return }
        library.saveAudio(chapter, in: story, at: position)
        lastSaved = position
    }

    private func observeItem() {
        mediaTask?.cancel()
        let notifications = NotificationCenter.default
        guard let item = player.currentItem else { return }
        mediaTask = Task { [weak self] in
            for await _ in notifications.notifications(named: AVPlayerItem.didPlayToEndTimeNotification, object: item) {
                guard let self, !Task.isCancelled, self.player.currentItem === item else { return }
                self.pause()
                if self.sleepAtChapterEnd { self.sleepAtChapterEnd = false }
                else { self.moveChapter(1) }
                return
            }
        }
    }

    private func updatePosition() {
        if player.currentItem?.status == .failed {
            error = player.currentItem?.error?.localizedDescription ?? "This chapter could not be played."
            if playing { pause() }
            return
        }
        guard !seeking, let chapter else { return }
        let seconds = player.currentTime().seconds
        guard seconds.isFinite else { return }
        position = min(max(seconds, 0), chapter.durationSec)
        if playing, abs(position - lastSaved) >= 3 { flush() }
    }

    private func updateNowPlaying() {
        guard !videoOwnsAudio, let story, let chapter else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: chapter.title,
            MPMediaItemPropertyAlbumTitle: story.manifest.title,
            MPMediaItemPropertyArtist: story.manifest.author,
            MPMediaItemPropertyPlaybackDuration: chapter.durationSec,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? speed : 0
        ]
    }

    private func updateCommands() {
        let center = MPRemoteCommandCenter.shared()
        let enabled = chapter != nil && !videoOwnsAudio
        for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand,
                        center.skipForwardCommand, center.skipBackwardCommand, center.nextTrackCommand,
                        center.previousTrackCommand, center.changePlaybackPositionCommand] {
            command.isEnabled = enabled
        }
    }
}
