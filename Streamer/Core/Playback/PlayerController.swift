import AVFoundation
import Observation
import UIKit

/// Owns the AVQueuePlayer, the `PlaybackQueue`, lock-screen metadata and the
/// skip policy. The player always holds at most two items: current + preloaded next.
@MainActor
@Observable
final class PlayerController: NSObject {
    private(set) var queue: PlaybackQueue?
    private(set) var playlistID: String?
    private(set) var playlistName: String?
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    private(set) var elapsed: TimeInterval = 0
    private(set) var duration: TimeInterval?
    private(set) var artwork: UIImage?
    var bannerMessage: String?                  // UI shows + clears

    var currentTrack: Track? { queue?.current }
    var onTrackChange: ((Track) -> Void)?       // metadata loading, state saving

    private let resolver: TrackURLResolver
    private let player = AVQueuePlayer()
    private let session: AudioSessionManager
    private let nowPlaying: NowPlayingCenter
    private var skipPolicy = SkipPolicy()
    private var itemIDs: [ObjectIdentifier: String] = [:]     // item → track id
    nonisolated(unsafe) private var timeObserver: Any?
    private var currentItemObservation: NSKeyValueObservation?
    private var itemObservers: [ObjectIdentifier: (status: NSKeyValueObservation, failure: NSObjectProtocol)] = [:]
    /// The item the queue's `current` track is playing from. A KVO change to a
    /// different item means the player advanced on its own.
    private weak var activeItem: AVPlayerItem?
    private var sessionActivated = false

    /// Finds out why a track failed to stream (one tiny Drive request).
    var diagnoseFailure: (@Sendable (Track) async -> DriveError?)?

    /// The asset already loading for a queued track, so metadata reads reuse
    /// its downloads instead of opening the file a second time.
    func asset(for trackID: String) -> AVURLAsset? {
        currentItem(withTrackID: trackID)?.asset as? AVURLAsset
    }

    init(resolver: TrackURLResolver,
         session: AudioSessionManager? = nil,
         nowPlaying: NowPlayingCenter? = nil) {
        self.resolver = resolver
        self.nowPlaying = nowPlaying ?? NowPlayingCenter(handlers: NowPlayingCenter.Handlers(
            play: { }, pause: { }, toggle: { }, next: { }, previous: { }, seek: { _ in }))
        let manager = session ?? AudioSessionManager()
        self.session = manager
        super.init()
        manager.onAction = { [weak self] action in
            MainActor.assumeIsolated {
                switch action {
                case .pause: self?.pause()
                case .resume: self?.resume()
                case .none: break
                }
            }
        }
        configurePlayer()
        self.nowPlaying.handlers = NowPlayingCenter.Handlers(
            play: { [weak self] in self?.resume() },
            pause: { [weak self] in self?.pause() },
            toggle: { [weak self] in self?.togglePlayPause() },
            next: { [weak self] in self?.next() },
            previous: { [weak self] in self?.previous() },
            seek: { [weak self] in self?.seek(to: $0) })
    }

    // MARK: - Public control

    func play(playlist: Playlist, startAt index: Int, shuffle: Bool) {
        queue = PlaybackQueue(tracks: playlist.tracks, startAt: index, shuffle: shuffle,
                              repeatMode: queue?.repeatMode ?? .off)
        playlistID = playlist.id
        playlistName = playlist.name
        start()
    }

    func play(track: Track, in playlist: Playlist) {
        guard let index = playlist.tracks.firstIndex(where: { $0.id == track.id }) else { return }
        play(playlist: playlist, startAt: index, shuffle: false)
    }

    func togglePlayPause() { isPlaying ? pause() : resume() }

    func pause() {
        player.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        // Songs are only fetched once the user presses Play.
        if player.items().isEmpty, queue?.current != nil {
            load(startPlaying: true)
            return
        }
        activateSession()
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func next() {
        guard var queue else { return }
        let previousTrack = queue.current?.id
        _ = queue.advance(auto: false)
        self.queue = queue
        rebuild(keepCurrent: queue.current?.id == previousTrack)
        if isPlaying { player.play() } else if queue.current != nil { seekToStart() }
        updateNowPlaying()
    }

    /// Previous: restart the track if more than 3 s in, otherwise go back.
    func previous() {
        guard var queue else { return }
        if elapsed > 3 {
            seek(to: 0)
            return
        }
        let previousTrack = queue.current?.id
        _ = queue.goBack()
        self.queue = queue
        rebuild(keepCurrent: queue.current?.id == previousTrack)
        if isPlaying { player.play() } else { seekToStart() }
        updateNowPlaying()
    }

    func seek(to seconds: TimeInterval) {
        guard !player.items().isEmpty else {
            pendingSeek = seconds   // applied when playback starts
            elapsed = seconds
            updateNowPlaying()
            return
        }
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        player.seek(to: time)
        elapsed = seconds
        updateNowPlaying()
    }

    func setShuffle(_ on: Bool) {
        guard var queue else { return }
        var rng = SystemRandomNumberGenerator()
        queue.setShuffle(on, using: &rng)
        self.queue = queue
        rebuild(keepCurrent: true)
    }

    func cycleRepeat() {
        guard var queue else { return }
        queue.repeatMode = queue.repeatMode.next()
        self.queue = queue
        rebuild(keepCurrent: true)
    }

    func playNext(_ track: Track) {
        guard var queue else { return }
        queue.playNext(track)
        self.queue = queue
        rebuild(keepCurrent: true)
    }

    func jump(to track: Track) {
        guard var queue else { return }
        let oldCurrent = queue.current?.id
        _ = queue.jump(toTrackID: track.id)
        self.queue = queue
        rebuild(keepCurrent: queue.current?.id == oldCurrent)
        notifyTrackChange()
    }

    /// Restores a paused queue from a previous launch.
    func restore(queue: PlaybackQueue, playlistID: String, playlistName: String, position: TimeInterval) {
        self.queue = queue
        self.playlistID = playlistID
        self.playlistName = playlistName
        isPlaying = false
        elapsed = position
        pendingSeek = position > 0 ? position : nil
        load(startPlaying: false)
        updateNowPlaying()
    }

    // MARK: - Player plumbing

    private func configurePlayer() {
        player.actionAtItemEnd = .advance
        player.automaticallyWaitsToMinimizeStalling = true

        currentItemObservation = player.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
            guard let self else { return }
            Task { @MainActor in self.handleCurrentItemChange() }
        }
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                self?.updateProgress(time)
            }
        }
    }

    private func handleCurrentItemChange() {
        let item = player.currentItem
        guard item !== activeItem else { return }

        guard let item else {
            // The player ran out of items.
            guard var queue, queue.current != nil else { return }
            if isPlaying, queue.advance(auto: true) != nil {
                // The preloaded item had failed and was dropped: move on.
                self.queue = queue
                load(startPlaying: true)
            } else {
                // End of the queue with repeat off: last track, paused at 0.
                isPlaying = false
                load(startPlaying: false)
            }
            updateNowPlaying()
            return
        }

        // The player advanced to the preloaded item.
        activeItem = item
        guard var queue, let trackID = itemIDs[ObjectIdentifier(item)] else { return }
        _ = queue.advance(auto: true)
        if queue.current?.id != trackID { _ = queue.jump(toTrackID: trackID) }
        self.queue = queue
        appendPreloadItem()
        notifyTrackChange()
        updateNowPlaying()
    }

    private func start() {
        skipPolicy = SkipPolicy()
        load(startPlaying: true)
    }

    /// Puts the queue's current track (and the next, preloaded) into the
    /// player. When not starting playback nothing is fetched: the items are
    /// created on the next Play, so a paused or restored app stays offline.
    private func load(startPlaying: Bool) {
        player.pause()
        for item in player.items() { remove(item) }
        activeItem = nil
        guard let current = queue?.current else { return }
        if startPlaying {
            activeItem = appendItem(for: current)
            if let next = queue?.peekNext() { appendItem(for: next) }
            if let pendingSeek {
                player.seek(to: CMTime(seconds: pendingSeek, preferredTimescale: 600))
                elapsed = pendingSeek
                self.pendingSeek = nil
            }
            resume()
        } else {
            if pendingSeek == nil { elapsed = 0 }
            duration = current.duration
        }
        notifyTrackChange()
    }

    private var pendingSeek: TimeInterval?

    /// Rebuilds items after a queue mutation; keeps the current item when the
    /// current track didn't change, then appends a fresh preloaded next item.
    private func rebuild(keepCurrent: Bool) {
        guard keepCurrent, let current = queue?.current,
              let item = currentItem(withTrackID: current.id) else {
            load(startPlaying: isPlaying)
            return
        }
        // Remove the preloaded (non-current) items, then append the new next.
        for existing in player.items() where existing !== item {
            remove(existing)
        }
        if let next = queue?.peekNext() { appendItem(for: next) }
        updateProgress(player.currentTime())
    }

    private func appendPreloadItem() {
        guard let next = queue?.peekNext(),
              currentItem(withTrackID: next.id) == nil else { return }
        appendItem(for: next)
    }

    @discardableResult
    private func appendItem(for track: Track, after previous: AVPlayerItem? = nil) -> AVPlayerItem {
        let item = AVPlayerItem(asset: resolver.makeAsset(for: track))
        itemIDs[ObjectIdentifier(item)] = track.id
        observeItem(item, track: track)
        player.insert(item, after: previous)
        return item
    }

    private func currentItem(withTrackID id: String) -> AVPlayerItem? {
        player.items().first { itemIDs[ObjectIdentifier($0)] == id }
    }

    private func seekToStart() {
        player.seek(to: .zero)
        elapsed = 0
    }

    private func updateProgress(_ time: CMTime) {
        elapsed = max(0, time.seconds)
        let seconds = player.currentItem?.duration.seconds ?? .nan
        duration = seconds.isFinite && seconds > 0 ? seconds : nil
        isBuffering = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
        updateNowPlaying()
    }

    private func updateNowPlaying() {
        nowPlaying.update(track: currentTrack, playlistName: playlistName, elapsed: elapsed,
                          duration: duration, isPlaying: isPlaying, artwork: artwork)
    }

    /// Puts newly read ID3 details into the queue so every screen agrees.
    func updateTrack(_ track: Track) {
        guard var queue else { return }
        queue.update(track)
        self.queue = queue
        updateNowPlaying()
    }

    /// Sets the Now Playing artwork for the current track (nil clears it).
    func setArtwork(_ image: UIImage?) {
        guard image != artwork else { return }
        artwork = image
        updateNowPlaying()
    }

    private func notifyTrackChange() {
        guard let track = currentTrack else { return }
        onTrackChange?(track)
    }

    private func activateSession() {
        guard !sessionActivated else { return }
        sessionActivated = true
        session.activate()
    }

    // MARK: - Item failure / readiness

    private func observeItem(_ item: AVPlayerItem, track: Track) {
        let failure = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self, weak item] _ in
            MainActor.assumeIsolated {
                guard let self, let item else { return }
                self.handleFailure(of: item, track: track)
            }
        }
        let status = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                switch item.status {
                case .failed: self?.handleFailure(of: item, track: track)
                case .readyToPlay: self?.skipPolicy.onSuccess()
                default: break
                }
            }
        }
        itemObservers[ObjectIdentifier(item)] = (status, failure)
    }

    /// `.readyToPlay` resets the failure counter (via the status observer);
    /// `.failed` routes through the skip policy. A failed *preloaded* item never
    /// interrupts the song that is playing.
    private func handleFailure(of item: AVPlayerItem, track: Track) {
        // Both the status KVO and the notification can report one failure.
        let id = ObjectIdentifier(item)
        guard itemIDs[id] != nil, !diagnosing.contains(id) else { return }
        guard let diagnoseFailure else {
            apply(skipPolicy.onFailure(trackID: track.id), to: item, track: track, cause: nil)
            return
        }
        diagnosing.insert(id)
        Task {
            let cause = await diagnoseFailure(track)
            diagnosing.remove(id)
            guard itemIDs[id] != nil else { return }   // removed while we asked
            apply(skipPolicy.onFailure(trackID: track.id, cause: cause), to: item, track: track, cause: cause)
        }
    }

    private var diagnosing: Set<ObjectIdentifier> = []

    private func apply(_ decision: SkipPolicy.Decision, to item: AVPlayerItem, track: Track, cause: DriveError?) {
        let isCurrent = item === player.currentItem
        switch decision {
        case .retry:
            // A fresh item in the same place; the key is re-read, so a just-fixed key works.
            let fresh = appendItem(for: track, after: item)
            if isCurrent { activeItem = fresh }
            remove(item)
            if isCurrent && isPlaying { player.play() }
        case .skip:
            remove(item)
            guard isCurrent else { return }   // preload dropped; handled when the current song ends
            bannerMessage = "Couldn't play \"\(track.title)\". Skipping."
            next()
        case .stop:
            bannerMessage = cause?.userMessage ?? "Playback stopped: several songs couldn't be loaded."
            // Drop every item and stay quiet until the user presses Play;
            // re-preparing the song here would ask Drive again in a loop.
            isPlaying = false
            if isCurrent { pendingSeek = elapsed > 0 ? elapsed : nil }
            for queued in player.items() { remove(queued) }
            activeItem = nil
            updateNowPlaying()
        }
    }

    private func remove(_ item: AVPlayerItem) {
        let id = ObjectIdentifier(item)
        if let observers = itemObservers.removeValue(forKey: id) {
            observers.status.invalidate()
            NotificationCenter.default.removeObserver(observers.failure)
        }
        itemIDs[id] = nil
        player.remove(item)
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
    }
}