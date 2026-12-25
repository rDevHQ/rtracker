import SwiftUI
import AppKit
import TrackerCore

/// Compact "Windowshade" Toolbar Mode for rTracker:
/// Displays song identity, transport + jukebox controls, live per-channel Paula visualizer
/// & waveform trace, song progress bar, LCD position/tempo readouts, LED filter, volume/VU,
/// Always-on-Top pin, and a 1-click Expand button.
struct ToolbarPlayerView: View {
    @ObservedObject var vm: TrackerViewModel

    static let contentHeight: CGFloat = 72
    static let minContentWidth: CGFloat = 680
    static let defaultContentWidth: CGFloat = 920

    private var songTitle: String {
        let trimmed = vm.module.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let url = vm.currentFileURL {
            return url.deletingPathExtension().lastPathComponent
        }
        return "Untitled"
    }

    private var progress: Double {
        if vm.totalDurationSeconds > 0 {
            return min(1.0, max(0.0, vm.elapsedSeconds / vm.totalDurationSeconds))
        }
        guard !vm.module.orders.isEmpty else { return 0 }
        let orderPos = Double(vm.isPlaying ? vm.playbackOrder : vm.selectedOrderIndex)
        return min(1.0, max(0.0, orderPos / Double(vm.module.orders.count)))
    }

    private var activeOrder: Int {
        vm.isPlaying ? vm.playbackOrder : vm.selectedOrderIndex
    }

    private var activePattern: Int {
        vm.isPlaying ? vm.playbackPattern : vm.editingPatternIndex
    }

    private var activeRow: Int {
        vm.isPlaying ? vm.playbackRow : vm.cursorRow
    }

    private var hasLibraryNavigation: Bool {
        !vm.playQueue.isEmpty || (vm.currentLibraryEntryID != nil && !SongLibraryManager.shared.filteredTracks.isEmpty)
    }

    var body: some View {
        HStack(spacing: 10) {
            // 1. Song Identity & Format Badge
            HStack(spacing: 8) {
                Circle()
                    .fill(vm.isPlaying ? StudioTheme.cyan : StudioTheme.textMuted.opacity(0.6))
                    .frame(width: 8, height: 8)
                    .shadow(color: vm.isPlaying ? StudioTheme.cyan.opacity(0.85) : .clear, radius: 5)

                VStack(alignment: .leading, spacing: 3) {
                    Text(songTitle)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text("\(vm.module.formatTag.rawValue) · \(vm.module.channelCount)CH")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.cyan)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(StudioTheme.cyan.opacity(0.12))
                            .cornerRadius(3)

                        if !vm.playQueue.isEmpty {
                            Text("+\(vm.playQueue.count) UP NEXT")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.amber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(StudioTheme.amber.opacity(0.14))
                                .cornerRadius(3)
                        } else if vm.hardwareProfile != .studio {
                            Text(vm.hardwareProfile.rawValue.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.amber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(StudioTheme.amber.opacity(0.12))
                                .cornerRadius(3)
                        }
                    }
                }
            }
            .frame(minWidth: 135, idealWidth: 170, maxWidth: 210, alignment: .leading)

            Divider().frame(height: 36).overlay(StudioTheme.border)

            // 2. Transport & Jukebox Cluster
            HStack(spacing: 4) {
                ToolbarIconButton(
                    icon: "backward.fill",
                    isActive: false,
                    activeColor: StudioTheme.cyan,
                    size: 28,
                    help: hasLibraryNavigation ? "Previous Track (←)" : "Previous Order (←)"
                ) {
                    vm.playPreviousTrackOrOrder()
                }

                Button {
                    vm.togglePlaySong()
                } label: {
                    Image(systemName: vm.isPlaying ? "stop.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(vm.isPlaying ? Color.black : StudioTheme.cyan)
                        .frame(width: 34, height: 30)
                        .background(vm.isPlaying ? StudioTheme.cyan : StudioTheme.cyan.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(StudioTheme.cyan.opacity(vm.isPlaying ? 1.0 : 0.5), lineWidth: 1)
                        )
                        .cornerRadius(6)
                        .shadow(color: vm.isPlaying ? StudioTheme.cyan.opacity(0.35) : .clear, radius: 6)
                }
                .buttonStyle(.plain)
                .help(vm.isPlaying ? "Stop Playback (Space)" : "Play Song (Space)")

                ToolbarIconButton(
                    icon: "forward.fill",
                    isActive: false,
                    activeColor: StudioTheme.cyan,
                    size: 28,
                    help: hasLibraryNavigation ? "Next Track (→)" : "Next Order (→)"
                ) {
                    vm.playNextTrackOrOrder()
                }

                ToolbarIconButton(
                    icon: "repeat",
                    isActive: false,
                    activeColor: StudioTheme.emerald,
                    size: 26,
                    help: "Loop Current Pattern"
                ) {
                    vm.playPattern()
                }
            }

            // 3. Center Recessed LCD Visualizer Deck (Live Paula Scope + Channel Bars + Progress)
            ToolbarLCDDeck(
                vm: vm,
                progress: progress,
                activeOrder: activeOrder,
                activePattern: activePattern,
                activeRow: activeRow
            )
            .frame(minWidth: 210, maxWidth: .infinity)

            // 4. Right Hardware / Volume / Window Controls
            HStack(spacing: 7) {
                // Amiga LED Filter Toggle
                Button {
                    vm.ledFilterEnabled.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(vm.ledFilterEnabled ? StudioTheme.coral : StudioTheme.textMuted.opacity(0.5))
                            .frame(width: 5.5, height: 5.5)
                            .shadow(color: vm.ledFilterEnabled ? StudioTheme.coral : .clear, radius: 3)
                        Text("LED")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(vm.ledFilterEnabled ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                    .padding(.horizontal, 7)
                    .frame(height: 26)
                    .background(vm.ledFilterEnabled ? StudioTheme.coral.opacity(0.16) : StudioTheme.elevatedBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5.5)
                            .stroke(vm.ledFilterEnabled ? StudioTheme.coral.opacity(0.5) : StudioTheme.border, lineWidth: 1)
                    )
                    .cornerRadius(5.5)
                }
                .buttonStyle(.plain)
                .help("Amiga A500 Low-Pass LED Filter (⌘L)")

                // Compact Volume + Stereo VU
                VStack(spacing: 3) {
                    Slider(value: $vm.masterVolume, in: 0...1.2)
                        .controlSize(.mini)
                        .frame(width: 64)
                        .tint(StudioTheme.cyan)
                    ToolbarStereoVU(peakL: vm.masterPeakL, peakR: vm.masterPeakR)
                        .frame(width: 64)
                }

                Divider().frame(height: 30).overlay(StudioTheme.border)

                // Always-on-Top Pin Toggle
                ToolbarIconButton(
                    icon: vm.isToolbarPinned ? "pin.fill" : "pin",
                    isActive: vm.isToolbarPinned,
                    activeColor: StudioTheme.amber,
                    size: 28,
                    help: vm.isToolbarPinned ? "Unpin Toolbar (Normal Window Level)" : "Pin Toolbar Always on Top"
                ) {
                    vm.toggleToolbarPinned()
                }

                // Expand Back to Full Window
                Button {
                    vm.toggleToolbarMode()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "rectangle.expand.vertical")
                            .font(.system(size: 11, weight: .semibold))
                        Text("FULL")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(StudioTheme.textPrimary)
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .background(StudioTheme.elevatedBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(StudioTheme.cyan.opacity(0.45), lineWidth: 1)
                    )
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help("Restore Full Studio Workspace (⌘3 or Esc)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: Self.contentHeight, maxHeight: Self.contentHeight)
        .background(StudioTheme.panelBg)
    }
}

// MARK: - Center Recessed LCD Deck

private struct ToolbarLCDDeck: View {
    @ObservedObject var vm: TrackerViewModel
    let progress: Double
    let activeOrder: Int
    let activePattern: Int
    let activeRow: Int

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                // Live Paula Mixed Oscilloscope Trace
                ToolbarMiniScope(
                    scopes: vm.channelScopes,
                    mutedChannels: vm.mutedChannels,
                    soloChannels: vm.soloChannels,
                    isPlaying: vm.isPlaying
                )
                .frame(width: 72, height: 34)

                // Interactive Per-Channel Mini Peak Bars (click a bar to mute/unmute!)
                HStack(alignment: .bottom, spacing: 2.5) {
                    ForEach(0..<vm.module.channelCount, id: \.self) { ch in
                        let peak = ch < vm.channelPeaks.count ? vm.channelPeaks[ch] : 0
                        let isMuted = vm.mutedChannels.contains(ch)
                        let isSolo = vm.soloChannels.contains(ch)
                        ToolbarChannelBar(
                            level: isMuted ? 0 : peak,
                            isMuted: isMuted,
                            isSolo: isSolo
                        )
                        .onTapGesture {
                            vm.toggleMute(channel: ch)
                        }
                        .help("CH \(ch + 1) — Click to \(isMuted ? "Unmute" : "Mute")")
                    }
                }
                .frame(minWidth: 44, maxWidth: 112, minHeight: 34, maxHeight: 34)

                Divider().frame(height: 30).overlay(StudioTheme.subtleBorder)

                // Compact Telemetry Readouts
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        lcdTag("POS", String(format: "%02X/%02X", activeOrder, max(0, vm.module.orders.count - 1)), StudioTheme.cyan)
                        lcdTag("PAT", String(format: "%02X", activePattern), StudioTheme.amber)
                        lcdTag("ROW", String(format: "%02X", activeRow), StudioTheme.emerald)
                    }

                    HStack(spacing: 8) {
                        Text("\(vm.formattedElapsedTime) / \(vm.formattedTotalTime)")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.textPrimary)

                        Text("\(vm.liveBPM) BPM · S\(String(format: "%02d", vm.liveSpeed))")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(StudioTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 9)
            .padding(.top, 5)
            .padding(.bottom, 5)

            // Bottom Song Progress Bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.white.opacity(0.06))
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [StudioTheme.cyan.opacity(0.75), StudioTheme.cyan],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * CGFloat(progress)))
                }
            }
            .frame(height: 3)
        }
        .background(StudioTheme.insetBg)
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(7)
    }

    private func lcdTag(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textMuted)
            Text(value)
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
        }
    }
}

// MARK: - Mini Paula Scope Canvas

private struct ToolbarMiniScope: View {
    let scopes: [[Float]]
    let mutedChannels: Set<Int>
    let soloChannels: Set<Int>
    let isPlaying: Bool

    var body: some View {
        Canvas { context, size in
            let midY = size.height * 0.5

            // Center baseline
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: midY))
            baseline.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(baseline, with: .color(Color.white.opacity(0.08)), lineWidth: 1)

            guard let sampleCount = scopes.first?.count, sampleCount > 1 else { return }

            let activeChannels = (0..<scopes.count).filter { ch in
                !mutedChannels.contains(ch)
                    && (soloChannels.isEmpty || soloChannels.contains(ch))
                    && scopes[ch].count == sampleCount
            }
            guard !activeChannels.isEmpty else { return }

            let norm = 1.0 / max(1.0, Float(activeChannels.count).squareRoot())
            let stepX = size.width / CGFloat(sampleCount - 1)
            let amp = size.height * 0.44

            var wavePath = Path()
            for i in 0..<sampleCount {
                var sum: Float = 0
                for ch in activeChannels {
                    sum += scopes[ch][i]
                }
                let sample = max(-1.0, min(1.0, sum * norm))
                let x = CGFloat(i) * stepX
                let y = midY - CGFloat(sample) * amp
                if i == 0 {
                    wavePath.move(to: CGPoint(x: x, y: y))
                } else {
                    wavePath.addLine(to: CGPoint(x: x, y: y))
                }
            }

            let strokeColor = isPlaying ? StudioTheme.cyan : StudioTheme.textMuted.opacity(0.45)
            context.stroke(wavePath, with: .color(strokeColor.opacity(0.3)), lineWidth: 3.0)
            context.stroke(wavePath, with: .color(strokeColor), lineWidth: 1.25)
        }
        .background(Color.black.opacity(0.28))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.subtleBorder, lineWidth: 1))
        .cornerRadius(4)
    }
}

// MARK: - Per-Channel Mini Peak Bar

private struct ToolbarChannelBar: View {
    let level: Float
    let isMuted: Bool
    let isSolo: Bool

    var body: some View {
        GeometryReader { geo in
            let clamped = CGFloat(min(1.0, max(0.0, level)))
            let barH = max(2, geo.size.height * clamped)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(isMuted ? StudioTheme.coral.opacity(0.14) : Color.white.opacity(0.06))
                if !isMuted {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(
                            LinearGradient(
                                colors: [StudioTheme.emerald, StudioTheme.amber, StudioTheme.coral],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(height: barH)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 1.5)
                    .stroke(isSolo ? StudioTheme.violet.opacity(0.8) : Color.clear, lineWidth: 1)
            )
        }
        .frame(maxWidth: 10)
        .contentShape(Rectangle())
    }
}

// MARK: - Mini Stereo VU

private struct ToolbarStereoVU: View {
    let peakL: Float
    let peakR: Float

    var body: some View {
        VStack(spacing: 2) {
            vuTrack(level: peakL)
            vuTrack(level: peakR)
        }
    }

    private func vuTrack(level: Float) -> some View {
        GeometryReader { geo in
            let w = geo.size.width * CGFloat(min(1.0, max(0.0, level)))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.08))
                RoundedRectangle(cornerRadius: 1)
                    .fill(
                        LinearGradient(
                            colors: [StudioTheme.emerald, StudioTheme.amber, StudioTheme.coral],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: w)
            }
        }
        .frame(height: 3)
    }
}

// MARK: - Compact Icon Button

private struct ToolbarIconButton: View {
    let icon: String
    let isActive: Bool
    let activeColor: Color
    let size: CGFloat
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isActive ? Color.black : StudioTheme.textPrimary)
                .frame(width: size, height: 28)
                .background(isActive ? activeColor : StudioTheme.elevatedBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isActive ? activeColor : StudioTheme.border, lineWidth: 1)
                )
                .cornerRadius(6)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - AppKit NSWindow Mode Controller

/// Synchronizes Toolbar Mode (windowshade collapse/expand, min/max size constraints,
/// top-left frame anchoring, and optional Always-on-Top floating level) with the hosting NSWindow.
struct WindowModeControllerView: NSViewRepresentable {
    let isToolbarMode: Bool
    let isPinned: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            if let window = view.window {
                context.coordinator.sync(window: window, isToolbarMode: isToolbarMode, isPinned: isPinned)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let toolbar = isToolbarMode
        let pinned = isPinned
        DispatchQueue.main.async {
            if let window = nsView.window {
                context.coordinator.sync(window: window, isToolbarMode: toolbar, isPinned: pinned)
            }
        }
    }

    final class Coordinator {
        private var lastToolbarMode: Bool = false
        private var lastPinned: Bool = false
        private var savedFullFrame: NSRect?

        func sync(window: NSWindow, isToolbarMode: Bool, isPinned: Bool) {
            let modeChanged = isToolbarMode != lastToolbarMode
            let pinChanged = isPinned != lastPinned

            if modeChanged {
                lastToolbarMode = isToolbarMode
                lastPinned = isPinned
                if isToolbarMode {
                    enterToolbarMode(window: window, isPinned: isPinned)
                } else {
                    exitToolbarMode(window: window)
                }
            } else if pinChanged {
                lastPinned = isPinned
                if isToolbarMode {
                    window.level = isPinned ? .floating : .normal
                }
            }
        }

        private func enterToolbarMode(window: NSWindow, isPinned: Bool) {
            if window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self, weak window] in
                    guard let self, let window, self.lastToolbarMode else { return }
                    self.applyToolbarFrame(window: window, isPinned: self.lastPinned)
                }
                return
            }

            if window.isMiniaturized {
                window.deminiaturize(nil)
            }

            applyToolbarFrame(window: window, isPinned: isPinned)
        }

        private func applyToolbarFrame(window: NSWindow, isPinned: Bool) {
            let currentFrame = window.frame
            savedFullFrame = currentFrame

            let contentH = ToolbarPlayerView.contentHeight
            let minContentW = ToolbarPlayerView.minContentWidth
            let preferredW = min(max(minContentW, ToolbarPlayerView.defaultContentWidth), max(minContentW, currentFrame.width))

            let minFrameSize = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: minContentW, height: contentH)).size
            let targetFrameSize = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: preferredW, height: contentH)).size

            window.minSize = minFrameSize
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: targetFrameSize.height)

            // Anchor to top-left (Windowshade collapses upward)
            var target = NSRect(
                x: currentFrame.origin.x,
                y: currentFrame.maxY - targetFrameSize.height,
                width: targetFrameSize.width,
                height: targetFrameSize.height
            )
            target = clampToVisibleScreen(target, window: window)

            window.level = isPinned ? .floating : .normal
            window.setFrame(target, display: true, animate: true)
        }

        private func exitToolbarMode(window: NSWindow) {
            window.level = .normal

            let minFullFrameSize = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 1120, height: 700)).size
            window.minSize = minFullFrameSize
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

            let currentFrame = window.frame
            let restoredSize = savedFullFrame?.size ?? NSSize(width: 1440, height: 860)
            let width = max(minFullFrameSize.width, restoredSize.width)
            let height = max(minFullFrameSize.height, restoredSize.height)

            // Expand downward from the toolbar's current top-left position
            var target = NSRect(
                x: currentFrame.origin.x,
                y: currentFrame.maxY - height,
                width: width,
                height: height
            )
            target = clampToVisibleScreen(target, window: window)

            window.setFrame(target, display: true, animate: true)
        }

        private func clampToVisibleScreen(_ rect: NSRect, window: NSWindow) -> NSRect {
            guard let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame else {
                return rect
            }
            var clamped = rect
            clamped.size.width = min(clamped.size.width, visible.width)
            clamped.size.height = min(clamped.size.height, visible.height)
            if clamped.maxX > visible.maxX {
                clamped.origin.x = visible.maxX - clamped.width
            }
            if clamped.minX < visible.minX {
                clamped.origin.x = visible.minX
            }
            if clamped.minY < visible.minY {
                clamped.origin.y = visible.minY
            }
            if clamped.maxY > visible.maxY {
                clamped.origin.y = visible.maxY - clamped.height
            }
            return clamped
        }
    }
}
