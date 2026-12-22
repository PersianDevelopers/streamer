import SwiftUI

/// The full player, presented as a sheet over an artwork-tinted background.
struct NowPlayingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrubValue: Double?

    var body: some View {
        Group {
            if let track = model.player.currentTrack {
                content(track)
            } else {
                Color.clear.onAppear { model.isNowPlayingPresented = false }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationBackground { background }
        .environment(\.colorScheme, .dark)
    }

    private func content(_ track: Track) -> some View {
        @Bindable var model = model
        let player = model.player
        return VStack(spacing: 20) {
            Group {
                if model.isUpNextShown {
                    UpNextView()
                } else {
                    artwork(track)
                }
            }
            .frame(maxHeight: .infinity)

            titleRow(track)
            scrubber
            PlayerControlsView()
            HStack(spacing: 10) {
                Image(systemName: "speaker.fill")
                VolumeSliderView().frame(height: 34)
                Image(systemName: "speaker.wave.3.fill")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .contain)

            bottomBar(player)
        }
        .padding(.horizontal, 24)
        .padding(.top, 32)
        .padding(.bottom, 8)
        .foregroundStyle(.white)
    }

    // MARK: - Pieces

    private func artwork(_ track: Track) -> some View {
        let player = model.player
        return CoverArtView(trackIDs: [track.id], seed: player.playlistID ?? track.id,
                            cornerRadius: Theme.Radius.nowPlaying)
            .shadow(color: .black.opacity(0.3), radius: 20, y: 10)
            .scaleEffect(reduceMotion ? 1 : (player.isPlaying ? 1 : 0.85))
            .opacity(reduceMotion && !player.isPlaying ? 0.8 : 1)
            .animation(.smooth, value: player.isPlaying)
            .frame(maxWidth: .infinity)
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -60 { player.next() }
                if value.translation.width > 60 { player.previous() }
            })
    }

    private func titleRow(_ track: Track) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .font(.title3.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(track.artist ?? model.player.playlistName ?? "")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Menu {
                if let id = model.player.playlistID, model.library.library?.playlist(id: id) != nil {
                    Button("Go to Playlist", systemImage: "music.note.list") {
                        model.showPlaylist(id: id)
                    }
                }
                if let id = model.player.playlistID, let playlist = model.library.library?.playlist(id: id) {
                    PlaylistDownloadButton(playlist: playlist)
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title2)
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("More")
        }
    }

    private var scrubber: some View {
        let player = model.player
        let duration = player.duration ?? 0
        let value = scrubValue ?? min(player.elapsed, duration)
        return VStack(spacing: 4) {
            Slider(value: Binding(get: { value }, set: { scrubValue = $0 }),
                   in: 0...max(duration, 1)) { editing in
                if !editing, let scrubValue {
                    player.seek(to: scrubValue)
                    self.scrubValue = nil
                }
            }
            .tint(.white)
            .disabled(player.duration == nil)
            .accessibilityLabel("Position")
            .accessibilityValue("\(spoken(value)) of \(spoken(duration))")

            HStack {
                Text(formatTime(value))
                Spacer()
                Text(duration > 0 ? "-" + formatTime(max(duration - value, 0)) : "--:--")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .accessibilityHidden(true)
        }
    }

    private func bottomBar(_ player: PlayerController) -> some View {
        @Bindable var model = model
        let shuffle = player.queue?.isShuffled ?? false
        let repeatMode = player.queue?.repeatMode ?? .off
        return HStack {
            toggle(symbol: "shuffle", label: "Shuffle", isOn: shuffle) { player.setShuffle(!shuffle) }
            Spacer()
            RoutePickerView().frame(width: 44, height: 44)
            Spacer()
            toggle(symbol: repeatMode == .one ? "repeat.1" : "repeat", label: "Repeat",
                   isOn: repeatMode != .off) { player.cycleRepeat() }
                .accessibilityValue(repeatMode == .off ? "Off" : (repeatMode == .one ? "One" : "All"))
            Spacer()
            toggle(symbol: "list.bullet", label: "Up Next", isOn: model.isUpNextShown) {
                withAnimation(.smooth) { model.isUpNextShown.toggle() }
            }
        }
        .padding(.horizontal, 8)
    }

    private func toggle(symbol: String, label: String, isOn: Bool,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(isOn ? Color.black : Color.white.opacity(0.7))
                .frame(width: 36, height: 36)
                .background(isOn ? Color.white.opacity(0.9) : Color.clear, in: .circle)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }

    // MARK: - Background

    private var background: some View {
        let base = tint
        return LinearGradient(colors: [base, base.mix(with: .black, by: 0.55)],
                              startPoint: .top, endPoint: .bottom)
            .animation(.smooth(duration: 0.6), value: model.player.currentTrack?.id)
            .ignoresSafeArea()
    }

    private var tint: Color {
        if let image = model.player.artwork, let color = ArtworkPalette.backgroundColor(of: image) {
            return Color(color)
        }
        let seed = model.player.playlistID ?? model.player.currentTrack?.id ?? "streamer"
        return Theme.coverColor(for: seed).mix(with: .black, by: 0.35)
    }

    private func spoken(_ seconds: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.unitsStyle = .full
        return formatter.string(from: seconds) ?? ""
    }
}
