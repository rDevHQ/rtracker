import SwiftUI
import AppKit
import TrackerCore

/// Lightweight registry that tracks the active/playing TrackerViewModel for the macOS Menu Bar
/// without causing 60Hz re-renders of the NSStatusItem label.
@MainActor
final class ActiveTrackerRegistry: ObservableObject {
    static let shared = ActiveTrackerRegistry()

    private struct WeakBox {
        weak var vm: TrackerViewModel?
    }

    private var boxes: [WeakBox] = []
    private var pendingOpenURL: URL?
    @Published private(set) var activeVM: TrackerViewModel?
    @Published private(set) var isPlaying: Bool = false
    @Published private(set) var trackTitle: String = ""
    @Published private(set) var isAnyMainWindowVisible: Bool = true

    private init() {}

    var truncatedTitle: String {
        let maxLen = 22
        if trackTitle.count <= maxLen { return trackTitle }
        return String(trackTitle.prefix(maxLen - 1)) + "…"
    }

    func register(_ vm: TrackerViewModel) {
        prune()
        if !boxes.contains(where: { $0.vm === vm }) {
            boxes.append(WeakBox(vm: vm))
        }
        if activeVM == nil {
            setActive(vm)
        }
        if let pending = pendingOpenURL {
            pendingOpenURL = nil
            Task { @MainActor [weak self, weak vm] in
                guard let vm else { return }
                let previousTitle = vm.windowTitle
                vm.openMod(from: pending)
                self?.setActive(vm)
                self?.showWindow(matchingTitles: [previousTitle, vm.windowTitle])
            }
        }
    }

    /// Opens a module file from Finder / external open events in an existing tracker window
    /// (preferring the active or frontmost tracker window), or queues it for the initial window on cold launch.
    func openExternalModule(_ url: URL) {
        prune()
        guard let vm = preferredOpenTargetVM() else {
            pendingOpenURL = url
            return
        }
        pendingOpenURL = nil
        let previousTitle = vm.windowTitle
        vm.openMod(from: url)
        setActive(vm)
        showWindow(matchingTitles: [previousTitle, vm.windowTitle])
    }

    var hasTrackerWindows: Bool {
        !trackerWindows().isEmpty
    }

    func setActive(_ vm: TrackerViewModel) {
        prune()
        if !boxes.contains(where: { $0.vm === vm }) {
            boxes.append(WeakBox(vm: vm))
        }
        if activeVM !== vm {
            activeVM = vm
        }
        syncSummary(from: vm)
    }

    /// Updates low-frequency menu bar label state only when values actually change.
    func syncSummary(from vm: TrackerViewModel) {
        if activeVM == nil {
            activeVM = vm
        }
        // Prefer whichever tab is actively playing
        if vm.isPlaying && activeVM !== vm {
            activeVM = vm
        }
        guard activeVM === vm else { return }

        let nextPlaying = vm.isPlaying
        let nextTitle = Self.displayTitle(for: vm)

        if isPlaying != nextPlaying {
            isPlaying = nextPlaying
        }
        if trackTitle != nextTitle {
            trackTitle = nextTitle
        }
    }

    func toggleMainWindowVisibility() {
        let mainWindows = trackerWindows()
        let anyVisible = mainWindows.contains { $0.isVisible && !$0.isMiniaturized }
        if anyVisible {
            for win in mainWindows {
                win.orderOut(nil)
            }
            isAnyMainWindowVisible = false
        } else {
            showMainWindows()
        }
    }

    func showMainWindows() {
        NSApp.activate(ignoringOtherApps: true)
        let mainWindows = trackerWindows()
        for win in mainWindows {
            if win.isMiniaturized {
                win.deminiaturize(nil)
            }
            win.makeKeyAndOrderFront(nil)
        }
        isAnyMainWindowVisible = true
    }

    func refreshWindowVisibility() {
        let visible = trackerWindows().contains { $0.isVisible && !$0.isMiniaturized }
        if isAnyMainWindowVisible != visible {
            isAnyMainWindowVisible = visible
        }
    }

    private func preferredOpenTargetVM() -> TrackerViewModel? {
        let liveVMs = boxes.compactMap(\.vm)
        if let keyTitle = NSApp.keyWindow?.title,
           let match = liveVMs.first(where: { $0.windowTitle == keyTitle }) {
            return match
        }
        if let mainTitle = NSApp.mainWindow?.title,
           let match = liveVMs.first(where: { $0.windowTitle == mainTitle }) {
            return match
        }
        if let activeVM, liveVMs.contains(where: { $0 === activeVM }) {
            return activeVM
        }
        return liveVMs.first
    }

    private func showWindow(matchingTitles titles: [String]) {
        NSApp.activate(ignoringOtherApps: true)
        let mainWindows = trackerWindows()
        if let matching = mainWindows.first(where: { titles.contains($0.title) }) {
            if matching.isMiniaturized {
                matching.deminiaturize(nil)
            }
            matching.makeKeyAndOrderFront(nil)
            isAnyMainWindowVisible = true
        } else {
            showMainWindows()
        }
    }

    private func trackerWindows() -> [NSWindow] {
        NSApp.windows.filter { win in
            // Exclude MenuBarExtra popover panels, tooltips, and About/Help utility windows
            guard !(win is NSPanel) else { return false }
            let id = win.identifier?.rawValue ?? ""
            if id.contains("about") || id.contains("help") { return false }
            return win.styleMask.contains(.titled) && win.canBecomeMain
        }
    }

    private func prune() {
        boxes.removeAll { $0.vm == nil }
        if activeVM == nil, let first = boxes.first?.vm {
            activeVM = first
            syncSummary(from: first)
        }
    }

    private static func displayTitle(for vm: TrackerViewModel) -> String {
        let trimmed = vm.module.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let url = vm.currentFileURL {
            return url.deletingPathExtension().lastPathComponent
        }
        return "Untitled"
    }
}

// MARK: - macOS Menu Bar Status Item Label

struct MenuBarLabelView: View {
    @ObservedObject var registry: ActiveTrackerRegistry

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: registry.isPlaying ? "waveform" : "music.note")
            if registry.isPlaying && !registry.trackTitle.isEmpty {
                Text(registry.truncatedTitle)
            }
        }
    }
}

// MARK: - macOS Menu Bar Popover Player

struct MenuBarPlayerPopover: View {
    @ObservedObject var registry: ActiveTrackerRegistry

    var body: some View {
        Group {
            if let vm = registry.activeVM {
                MenuBarPlayerContent(vm: vm, registry: registry)
            } else {
                VStack(spacing: 10) {
                    Text("rTracker")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Button("Open rTracker") {
                        registry.showMainWindows()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(StudioTheme.cyan)
                }
                .padding(16)
                .frame(width: 240)
            }
        }
        .background(StudioTheme.windowBg)
        .preferredColorScheme(.dark)
    }
}

private struct MenuBarPlayerContent: View {
    @ObservedObject var vm: TrackerViewModel
    @ObservedObject var registry: ActiveTrackerRegistry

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

    var body: some View {
        VStack(spacing: 10) {
            // Header: Status LED + Title + Format Badge
            HStack(spacing: 8) {
                Circle()
                    .fill(vm.isPlaying ? StudioTheme.cyan : StudioTheme.textMuted.opacity(0.6))
                    .frame(width: 8, height: 8)
                    .shadow(color: vm.isPlaying ? StudioTheme.cyan.opacity(0.85) : .clear, radius: 5)

                VStack(alignment: .leading, spacing: 2) {
                    Text(songTitle)
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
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

                        if vm.hardwareProfile != .studio {
                            Text(vm.hardwareProfile.rawValue.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.amber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(StudioTheme.amber.opacity(0.12))
                                .cornerRadius(3)
                        }

                        if !vm.playQueue.isEmpty {
                            Text("+\(vm.playQueue.count) QUEUED")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.emerald)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(StudioTheme.emerald.opacity(0.12))
                                .cornerRadius(3)
                        }
                    }
                }

                Spacer(minLength: 4)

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
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                    }
                    .foregroundStyle(vm.ledFilterEnabled ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(vm.ledFilterEnabled ? StudioTheme.coral.opacity(0.16) : StudioTheme.elevatedBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(vm.ledFilterEnabled ? StudioTheme.coral.opacity(0.5) : StudioTheme.border, lineWidth: 1)
                    )
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .help("Amiga A500 Low-Pass LED Filter")
            }

            // Live Paula Scope + Channel Bars + Telemetry LCD
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ToolbarMiniScope(
                        scopes: vm.channelScopes,
                        mutedChannels: vm.mutedChannels,
                        soloChannels: vm.soloChannels,
                        isPlaying: vm.isPlaying
                    )
                    .frame(width: 96, height: 42)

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
                    .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42)
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 6)

                Divider().overlay(StudioTheme.subtleBorder)

                HStack(spacing: 8) {
                    lcdPair("POS", String(format: "%02X/%02X", activeOrder, max(0, vm.module.orders.count - 1)), StudioTheme.cyan)
                    lcdPair("PAT", String(format: "%02X", activePattern), StudioTheme.amber)
                    lcdPair("ROW", String(format: "%02X", activeRow), StudioTheme.emerald)
                    Spacer()
                    Text("\(vm.formattedElapsedTime)/\(vm.formattedTotalTime)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textPrimary)
                    Text("\(vm.liveBPM) BPM")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)

                // Song Progress Bar
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.06))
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

            // Transport Controls + Volume / Stereo VU
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ToolbarIconButton(
                        icon: "backward.fill",
                        isActive: false,
                        activeColor: StudioTheme.cyan,
                        size: 28,
                        help: "Previous Track / Order"
                    ) {
                        vm.playPreviousTrackOrOrder()
                    }

                    Button {
                        vm.togglePlaySong()
                    } label: {
                        Image(systemName: vm.isPlaying ? "stop.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(vm.isPlaying ? Color.black : StudioTheme.cyan)
                            .frame(width: 38, height: 28)
                            .background(vm.isPlaying ? StudioTheme.cyan : StudioTheme.cyan.opacity(0.14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(StudioTheme.cyan.opacity(vm.isPlaying ? 1.0 : 0.5), lineWidth: 1)
                            )
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .help(vm.isPlaying ? "Stop" : "Play")

                    ToolbarIconButton(
                        icon: "forward.fill",
                        isActive: false,
                        activeColor: StudioTheme.cyan,
                        size: 28,
                        help: "Next Track / Order"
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

                Spacer(minLength: 4)

                VStack(spacing: 3) {
                    Slider(value: $vm.masterVolume, in: 0...1.2)
                        .controlSize(.mini)
                        .frame(width: 96)
                        .tint(StudioTheme.cyan)
                    ToolbarStereoVU(peakL: vm.masterPeakL, peakR: vm.masterPeakR)
                        .frame(width: 96)
                }
            }

            if let upNext = vm.playQueue.first {
                HStack(spacing: 6) {
                    Text("UP NEXT")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.amber)
                    Text(upNext.title)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(StudioTheme.panelBg)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.subtleBorder, lineWidth: 1))
                .cornerRadius(5)
            }

            Divider().overlay(StudioTheme.border)

            // Window & App Actions
            HStack(spacing: 6) {
                if !registry.isAnyMainWindowVisible || vm.isToolbarMode {
                    Button {
                        registry.showMainWindows()
                        if vm.isToolbarMode {
                            vm.toggleToolbarMode()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "macwindow")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Full Window")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(StudioTheme.textPrimary)
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.cyan.opacity(0.45), lineWidth: 1))
                        .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                    .help("Open Full Studio Window")
                }

                if !registry.isAnyMainWindowVisible || !vm.isToolbarMode {
                    Button {
                        registry.showMainWindows()
                        if !vm.isToolbarMode {
                            vm.toggleToolbarMode()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "rectangle.compress.vertical")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Toolbar")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(StudioTheme.cyan)
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.cyan.opacity(0.35), lineWidth: 1))
                        .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                    .help("Open Floating Toolbar Mode")
                }

                if registry.isAnyMainWindowVisible {
                    Button {
                        registry.toggleMainWindowVisibility()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "eye.slash")
                                .font(.system(size: 10, weight: .semibold))
                            Text("Hide")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(StudioTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
                        .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                    .help("Hide Window to Menu Bar")
                }

                Spacer()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Text("Quit")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(width: 344)
        .background(StudioTheme.windowBg)
        .onAppear {
            registry.refreshWindowVisibility()
        }
    }

    private func lcdPair(_ label: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 2.5) {
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textMuted)
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
        }
    }
}
