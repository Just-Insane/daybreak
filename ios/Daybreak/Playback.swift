import AVFoundation
import AVKit
import MediaPlayer
import SwiftUI
import UIKit

@MainActor
@Observable
final class Playback {
    private(set) var episode: DaybreakItem?
    private(set) var isPlaying = false
    private(set) var position: Double = 0
    private(set) var duration: Double = 78
    private(set) var speed: Float = 1
    private(set) var failure: String?
    private(set) var queue: [DaybreakItem] = []
    private(set) var timerMinutes: Int?
    private var player: AVAudioPlayer?
    private var ticker: Task<Void, Never>?
    private var sleepTimer: Task<Void, Never>?
    private var commandTokens: [(MPRemoteCommand, Any)] = []
    private var resumeAfterInterruption = false

    func enqueue(_ item: DaybreakItem) {
        guard !queue.contains(where: { $0.id == item.id }) else { return }
        queue.append(item)
    }

    func removeFromQueue(at offsets: IndexSet) {
        queue.remove(atOffsets: offsets)
    }

    func startQueued(_ item: DaybreakItem) {
        queue.removeAll { $0.id == item.id }
        if episode?.id == item.id { seek(0); resume() }
        else { play(item) }
    }

    func play(_ item: DaybreakItem) {
        if episode?.id == item.id {
            toggle()
            return
        }
        do {
            guard let url = Bundle.main.url(forResource: "daybreak-sample", withExtension: "mp3") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let next = try AVAudioPlayer(contentsOf: url)
            next.enableRate = true
            next.rate = speed
            pause()
            player = next
            episode = item
            queue.removeAll { $0.id == item.id }
            duration = next.duration
            next.currentTime = min(UserDefaults.standard.double(forKey: "episode." + item.id), max(0, duration - 1))
            position = next.currentTime
            failure = nil
            installRemoteCommands()
            resume()
        } catch {
            failure = "This sample episode could not load."
        }
    }

    func toggle() {
        if isPlaying { pause() }
        else { resume() }
    }

    private func resume() {
        guard let player else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
            if duration - position < 0.5 { player.currentTime = 0 }
            isPlaying = player.play()
            failure = isPlaying ? nil : "Playback could not start."
            if isPlaying { startTicker() }
            updateSystemPlayer()
        } catch {
            failure = "Audio playback is unavailable."
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        ticker?.cancel()
        ticker = nil
        storePosition()
        updateSystemPlayer()
    }

    func seek(_ seconds: Double) {
        guard let player else { return }
        player.currentTime = min(max(0, seconds), duration)
        storePosition()
        updateSystemPlayer()
    }

    func setSpeed(_ value: Float) {
        speed = value
        player?.rate = value
        updateSystemPlayer()
    }

    func stopAfter(_ minutes: Int?) {
        sleepTimer?.cancel()
        sleepTimer = nil
        timerMinutes = minutes
        guard let minutes else { return }
        sleepTimer = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(minutes * 60))
                self?.pause()
                self?.timerMinutes = nil
            } catch { }
        }
    }

    func handleInterruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            resumeAfterInterruption = isPlaying
            pause()
        } else {
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                resume()
            }
            resumeAfterInterruption = false
        }
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) }
                catch { return }
                guard let self, let player else { return }
                if !player.isPlaying {
                    seek(duration)
                    pause()
                    if let next = queue.first { startQueued(next) }
                    return
                }
                storePosition()
            }
        }
    }

    private func storePosition() {
        guard let player, let episode else { return }
        position = player.currentTime
        UserDefaults.standard.set(position >= duration - 0.5 ? 0 : position, forKey: "episode." + episode.id)
    }

    private func installRemoteCommands() {
        guard commandTokens.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipForwardCommand.preferredIntervals = [30]
        register(center.playCommand) { $0.resume() }
        register(center.pauseCommand) { $0.pause() }
        register(center.togglePlayPauseCommand) { $0.toggle() }
        register(center.skipBackwardCommand) { $0.seek($0.position - 15) }
        register(center.skipForwardCommand) { $0.seek($0.position + 30) }
        let command = center.changePlaybackPositionCommand
        command.isEnabled = true
        let token = command.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let seconds = event.positionTime
            Task { @MainActor in self?.seek(seconds) }
            return .success
        }
        commandTokens.append((command, token))
    }

    private func register(_ command: MPRemoteCommand, action: @escaping @MainActor (Playback) -> Void) {
        command.isEnabled = true
        let token = command.addTarget { [weak self] _ in
            Task { @MainActor in
                if let self { action(self) }
            }
            return .success
        }
        commandTokens.append((command, token))
    }

    private func updateSystemPlayer() {
        guard let episode else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: episode.title,
            MPMediaItemPropertyArtist: episode.accountLabel,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? speed : 0
        ]
    }
}

struct EpisodeArtwork: View {
    private static let cover = Bundle.main.url(forResource: "daybreak-cover", withExtension: "jpg")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    var body: some View {
        Group {
            if let cover = Self.cover {
                Image(uiImage: cover).resizable().scaledToFit()
            } else {
                Color.indigo.overlay { Image(systemName: "waveform") }
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

struct MiniPlayer: View {
    let playback: Playback
    let open: () -> Void

    var body: some View {
        if let episode = playback.episode {
            HStack(spacing: 12) {
                Button(action: open) {
                    HStack(spacing: 10) {
                        EpisodeArtwork().frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(episode.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(episode.accountLabel).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Now Playing, " + episode.title)
                Button { playback.toggle() } label: {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playback.isPlaying ? "Pause" : "Play")
            }
            .padding(.horizontal, 14)
        }
    }
}

struct NowPlaying: View {
    let playback: Playback
    @Environment(\.dismiss) private var dismiss
    @State private var draftPosition: Double?
    @State private var showQueue = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    EpisodeArtwork().frame(maxWidth: 320).frame(maxWidth: .infinity)
                    Text(playback.episode?.title ?? "Now Playing").font(.largeTitle.bold())
                    Text(playback.episode?.accountLabel ?? "").foregroundStyle(.secondary)
                    if let failure = playback.failure { Text(failure).foregroundStyle(.secondary) }
                    Slider(value: Binding(
                        get: { draftPosition ?? playback.position },
                        set: { draftPosition = $0 }
                    ), in: 0...max(playback.duration, 1), onEditingChanged: { editing in
                        if !editing, let draftPosition {
                            playback.seek(draftPosition)
                            self.draftPosition = nil
                        }
                    })
                    .accessibilityLabel("Playback position")
                    HStack {
                        Text(time(draftPosition ?? playback.position))
                        Spacer()
                        Text(time(playback.duration))
                    }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    HStack(spacing: 26) {
                        Button { playback.seek(playback.position - 15) } label: { Image(systemName: "gobackward.15") }
                            .accessibilityLabel("Back 15 seconds")
                        Button { playback.toggle() } label: { Image(systemName: playback.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 62)) }
                            .accessibilityLabel(playback.isPlaying ? "Pause" : "Play")
                        Button { playback.seek(playback.position + 30) } label: { Image(systemName: "goforward.30") }
                            .accessibilityLabel("Forward 30 seconds")
                    }
                    .font(.title2).frame(maxWidth: .infinity)
                    HStack {
                        Menu {
                            ForEach([Float(0.75), 1, 1.25, 1.5, 2], id: \.self) { speed in
                                Button(speed.formatted() + "×") { playback.setSpeed(speed) }
                            }
                        } label: { Label(playback.speed.formatted() + "×", systemImage: "speedometer") }
                        Spacer()
                        Menu {
                            Button("Off") { playback.stopAfter(nil) }
                            ForEach([15, 30, 60], id: \.self) { minutes in
                                Button("\(minutes) minutes") { playback.stopAfter(minutes) }
                            }
                        } label: { Label(playback.timerMinutes.map { "\($0) min" } ?? "Sleep timer", systemImage: "moon") }
                    }
                    .font(.subheadline.weight(.medium))
                    HStack {
                        Button { showQueue = true } label: {
                            Label("Queue", systemImage: "list.bullet")
                        }
                        .buttonStyle(.bordered)
                        Spacer()
                        AudioRoutePicker().frame(width: 44, height: 44)
                    }
                }
                .padding(20).frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
            .navigationTitle("Now Playing").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showQueue) { QueueView(playback: playback) }
        }
    }

    private func time(_ value: Double) -> String {
        let seconds = Int(max(0, value))
        return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
}


private struct AudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .white
        picker.activeTintColor = .systemOrange
        picker.accessibilityLabel = "AirPlay"
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) { }
}

private struct QueueView: View {
    let playback: Playback
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if playback.queue.isEmpty {
                    ContentUnavailableView("Queue is empty", systemImage: "list.bullet",
                                           description: Text("Add an episode from its detail screen."))
                }
                ForEach(playback.queue) { item in
                    Button(item.title) { playback.startQueued(item) }
                }
                .onDelete(perform: playback.removeFromQueue)
            }
            .navigationTitle("Up Next")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}
