import AVFoundation
import OSLog
import SwiftUI
import UIKit

struct StoryVideoView<Actions: View>: View {
    let story: CatalogStory
    let clip: StoryManifest.Clip
    let active: Bool
    let preload: Bool
    let episodeMode: Bool
    let startAt: Double
    let audio: StoryAudioPlayer
    var onProgress: (Double) -> Void = { _ in }
    var onFinished: (() -> Void)?
    @ViewBuilder let actions: () -> Actions

    @Environment(\.scenePhase) private var scenePhase
    @State private var player = AVPlayer()
    @State private var prepared = false
    @State private var audible = false
    @State private var playing = false
    @State private var captionsEnabled = true
    @State private var captions: StoryCaptions?
    @State private var captionLine = ""
    @State private var error: String?
    @State private var position = 0.0
    @State private var scrubPosition = 0.0
    @State private var scrubbing = false
    @State private var lastSaved = -1.0
    @State private var rendered = false
    @State private var ended = false
    @State private var episodeStarted = false
    @State private var captionGroup: AVMediaSelectionGroup?
    @State private var frameRequestedAt: Date?
    @State private var waiting = false
    private static var playbackLog: Logger { Logger(subsystem: "com.readerflow.ReaderFlow", category: "StoryVideo") }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomLeading) {
                Color.black
                if let path = clip.posterPath {
                    StoryArtwork(story: story, path: path, fallback: "play.rectangle")
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
                if prepared {
                    StoryPlayerLayer(player: player) { ready in
                        rendered = ready
                        if ready { logFirstFrame() }
                    }
                        .opacity(rendered ? 1 : 0)
                }
                Button(action: togglePlayback) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playing ? "Pause Video" : "Play Video")
                if active && playing && waiting {
                    ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                        .accessibilityLabel("Buffering")
                }
                if active && (!playing || error != nil) {
                    VStack(spacing: 12) {
                        if let error {
                            Text(error).font(.callout)
                            Button("Retry") { retry() }.buttonStyle(.borderedProminent)
                        } else {
                            Button(action: togglePlayback) {
                                Image(systemName: "play.fill")
                                    .font(.title)
                                    .padding(20)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            .accessibilityLabel("Play Video")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                information
            }
            .clipped()
        }
        .foregroundStyle(.white)
        .task(id: preload || active) {
            if preload || active { prepare() }
            else { discard() }
        }
        .task(id: active && scenePhase == .active) {
            guard active, scenePhase == .active else {
                stop()
                return
            }
            begin()
            while !Task.isCancelled {
                sample()
                do { try await Task.sleep(for: .milliseconds(120)) } catch { break }
            }
        }
        .task(id: active && prepared) {
            if active && prepared { await loadCaptions() }
        }
        .onChange(of: captionsEnabled) { _, _ in applyNativeCaptions() }
        .onChange(of: audio.videoOwnsAudio) { _, ownsAudio in
            if !ownsAudio, audible {
                audible = false
                player.isMuted = true
            }
        }
        .onDisappear { stop() }
        .accessibilityIdentifier("story-video-\(clip.id)")
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 12) {
            if captionsEnabled, !captionLine.isEmpty {
                Text(captionLine)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(8)
                    .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                    .frame(maxWidth: .infinity)
            }
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(clip.episodeNumber.map { "Episode \($0)" } ?? (story.episodes.contains(clip) ? "Episode" : "Trailer"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.76))
                    Text(story.manifest.title).font(.system(.title, design: .serif, weight: .semibold))
                    Text(clip.title).font(.subheadline)
                }
                Spacer()
                if active {
                    Button(action: toggleAudio) {
                        Image(systemName: audible ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    }
                    .accessibilityLabel(audible ? "Mute Video" : "Unmute Video")
                    if captions != nil || captionGroup != nil {
                        Button { captionsEnabled.toggle() } label: {
                            Image(systemName: captionsEnabled ? "captions.bubble.fill" : "captions.bubble")
                        }
                        .accessibilityLabel(captionsEnabled ? "Hide Captions" : "Show Captions")
                    }
                }
            }
            if episodeMode {
                Slider(value: $scrubPosition, in: 0...max(clip.durationSec, 1)) { editing in
                    scrubbing = editing
                    if !editing {
                        seek(scrubPosition)
                        savePosition()
                    }
                }
                .accessibilityLabel("Episode Position")
            }
            actions()
        }
        .buttonStyle(.bordered)
        .tint(.white)
        .padding(18)
        .padding(.top, 36)
        .background {
            LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
        }
    }

    private func prepare() {
        guard !prepared, story.canPlay(clip) else { return }
        do {
            let url = try story.asset(clip.videoPath)
            player.isMuted = !audible
            player.allowsExternalPlayback = false
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
            prepared = true
            if startAt > 0, position == 0 { seek(startAt) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func discard() {
        guard prepared else { return }
        stop()
        player.replaceCurrentItem(with: nil)
        prepared = false
        rendered = false
        ended = false
        captionGroup = nil
    }

    private func begin() {
        prepare()
        guard prepared, error == nil else { return }
        if episodeMode, !episodeStarted {
            episodeStarted = true
            if audio.takeVideoAudio() {
                audible = true
                player.isMuted = false
            }
        }
        frameRequestedAt = .now
        if rendered { logFirstFrame() }
        player.play()
        playing = true
    }

    private func retry() {
        discard()
        position = 0
        error = nil
        begin()
    }

    private func stop() {
        player.pause()
        waiting = false
        frameRequestedAt = nil
        if playing || audible { savePosition() }
        playing = false
        if audible {
            audible = false
            player.isMuted = true
            audio.releaseVideoAudio()
        }
    }

    private func togglePlayback() {
        guard active, scenePhase == .active else { return }
        if playing {
            player.pause()
            playing = false
            savePosition()
        } else {
            if ended {
                ended = false
                seek(0)
            }
            begin()
        }
    }

    private func toggleAudio() {
        if audible {
            audible = false
            player.isMuted = true
            audio.releaseVideoAudio()
        } else if audio.takeVideoAudio() {
            audible = true
            player.isMuted = false
        }
    }

    private func seek(_ seconds: Double) {
        position = seconds
        scrubPosition = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    private func sample() {
        guard let item = player.currentItem else { return }
        let isWaiting = playing && player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        if !waiting, isWaiting, rendered {
            Self.playbackLog.debug("Video buffering for item \(clip.id, privacy: .public)")
        }
        if waiting != isWaiting { waiting = isWaiting }
        if item.status == .failed {
            error = item.error?.localizedDescription ?? "This video could not be played."
            stop()
            return
        }
        let seconds = player.currentTime().seconds
        guard seconds.isFinite, seconds >= 0 else { return }
        let line = captions?.text(at: seconds) ?? ""
        if line != captionLine { captionLine = line }
        if episodeMode {
            position = min(seconds, clip.durationSec)
            if !scrubbing { scrubPosition = position }
            if playing, abs(position - lastSaved) >= 2 { savePosition() }
        }
        if playing, !ended, item.status == .readyToPlay,
           item.duration.seconds.isFinite, seconds >= item.duration.seconds - 0.05 {
            if episodeMode {
                ended = true
                stop()
                onFinished?()
            } else {
                seek(0)
                player.play()
            }
        }
    }

    private func savePosition() {
        guard episodeMode, position > 0 else { return }
        onProgress(position)
        lastSaved = position
    }

    private func logFirstFrame() {
        guard let frameRequestedAt else { return }
        self.frameRequestedAt = nil
        let milliseconds = Int(Date.now.timeIntervalSince(frameRequestedAt) * 1000)
        Self.playbackLog.debug("First frame for \(clip.id, privacy: .public) in \(milliseconds)ms")
    }

    private func loadCaptions() async {
        if let path = clip.captionsPath, let url = try? story.asset(path),
           let data = try? await StoryCatalog.contents(url),
           let text = String(data: data, encoding: .utf8), !Task.isCancelled {
            captions = StoryCaptions(text)
        } else if let item = player.currentItem,
                  let group = try? await item.asset.loadMediaSelectionGroup(for: .legible),
                  !Task.isCancelled, player.currentItem === item {
            captionGroup = group
            applyNativeCaptions()
        }
    }

    private func applyNativeCaptions() {
        guard let captionGroup, let item = player.currentItem else { return }
        item.select(captionsEnabled ? captionGroup.defaultOption ?? captionGroup.options.first : nil, in: captionGroup)
    }
}

private struct StoryPlayerLayer: UIViewRepresentable {
    let player: AVPlayer
    let ready: @MainActor @Sendable (Bool) -> Void

    func makeUIView(context: Context) -> PlayerHost {
        let view = PlayerHost()
        view.layerPlayer.videoGravity = .resizeAspect
        view.layerPlayer.player = player
        view.observation = view.layerPlayer.observe(\.isReadyForDisplay, options: [.new]) { layer, _ in
            let value = layer.isReadyForDisplay
            DispatchQueue.main.async { ready(value) }
        }
        return view
    }

    func updateUIView(_ view: PlayerHost, context: Context) {
        if view.layerPlayer.player !== player { view.layerPlayer.player = player }
    }

    final class PlayerHost: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var layerPlayer: AVPlayerLayer { layer as! AVPlayerLayer }
        var observation: NSKeyValueObservation?
    }
}

struct StoryArtwork: View {
    let story: CatalogStory
    let path: String?
    let fallback: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                ZStack {
                    Rectangle().fill(Color(red: 0.12, green: 0.22, blue: 0.24))
                    Image(systemName: fallback).font(.largeTitle).foregroundStyle(.white.opacity(0.62))
                }
            }
        }
        .task(id: path) {
            image = nil
            guard let path, let url = try? story.asset(path),
                  let data = try? await StoryCatalog.contents(url), !Task.isCancelled else { return }
            image = UIImage(data: data)
        }
        .accessibilityHidden(true)
    }
}
