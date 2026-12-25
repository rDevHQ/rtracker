import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TrackerCore

/// Sub-column within a single tracker channel cell: `C-2 01 C40`
enum PatternSubColumn: Int, CaseIterable {
    case note = 0
    case sampleHigh = 1
    case sampleLow = 2
    case effectCmd = 3
    case effectHigh = 4
    case effectLow = 5
}

/// Which of the 3 main columns currently owns keyboard navigation.
enum TrackerFocusPane: Equatable {
    case orders
    case pattern
    case samples
}

/// Top-level workspace mode: full 3-column Tracker editor vs. Song Library / Jukebox.
enum WorkspaceMode: String, CaseIterable, Equatable {
    case tracker = "TRACKER"
    case library = "LIBRARY"
}

@MainActor
final class TrackerViewModel: ObservableObject {
    @Published var module: TrackerModule
    @Published var currentFileURL: URL?
    @Published var hasUnsavedChanges: Bool = false
    @Published var statusMessage: String = "Ready — Press Space to play, Esc to toggle Edit Mode"

    // Transport & live telemetry
    @Published var isPlaying: Bool = false
    @Published var playbackOrder: Int = 0
    @Published var playbackPattern: Int = 0
    @Published var playbackRow: Int = 0
    @Published var liveSpeed: Int = 6
    @Published var liveBPM: Int = 125
    @Published var elapsedSeconds: Double = 0
    @Published var totalDurationSeconds: Double = 0
    @Published var channelPeaks: [Float] = []
    @Published var channelScopes: [[Float]] = []
    @Published var masterPeakL: Float = 0
    @Published var masterPeakR: Float = 0

    // Live Sample Preview / Piano highlight state
    @Published var activePreviewNoteIndex: Int? = nil
    @Published var activePreviewSampleId: Int? = nil
    @Published var isPreviewLoopedPlaying: Bool = false
    private var previewHighlightWorkItem: DispatchWorkItem?

    // Editing state
    @Published var workspaceMode: WorkspaceMode = .tracker
    @Published var isToolbarMode: Bool = false
    @Published var isToolbarPinned: Bool = false
    @Published var autoAdvanceLibrary: Bool = true
    @Published var shuffleLibrary: Bool = false
    @Published var currentLibraryEntryID: String? = nil
    @Published var playQueue: [ModuleFileMetadata] = []
    private var lastObservedSongLoopCount: Int = 0

    @Published var focusedPane: TrackerFocusPane = .pattern {
        didSet {
            resignTextFieldFocus()
        }
    }
    @Published var selectedOrderIndex: Int = 0
    @Published var editingPatternIndex: Int = 0
    @Published var cursorRow: Int = 0
    @Published var cursorChannel: Int = 0
    @Published var cursorSubColumn: PatternSubColumn = .note
    @Published var selectionAnchorRow: Int? = nil
    @Published var selectionAnchorChannel: Int? = nil
    @Published var isEditMode: Bool = false
    @Published var editStep: Int = 1
    @Published var baseOctave: Int = 2 // 1..3 (NoiseTracker standard)
    @Published var selectedSample: Int = 1 // 1..31
    @Published var followPlayhead: Bool = true
    @Published var barLoopRange: ClosedRange<Int>? = nil
    @Published var patternLabels: [Int: String] = [:]

    // Mixer & Amiga hardware emulation
    @Published var mutedChannels: Set<Int> = []
    @Published var soloChannels: Set<Int> = []
    @Published var stereoSeparation: Float = 0.72 {
        didSet { engine.setStereoSeparation(stereoSeparation) }
    }
    @Published var masterVolume: Float = 0.85 {
        didSet { engine.setMasterVolume(masterVolume) }
    }
    @Published var ledFilterEnabled: Bool = false {
        didSet { engine.setLEDFilter(ledFilterEnabled) }
    }
    @Published var linearInterpolation: Bool = true {
        didSet { engine.setLinearInterpolation(linearInterpolation) }
    }
    @Published var hardwareProfile: AmigaHardwareProfile = .studio

    // Audio Sampler (Hardware Synth / Mic REC)
    @Published var samplerState: SamplerState = .idle
    @Published var samplerInputLevel: Float = 0.0
    var isSamplingAudio: Bool { samplerState != .idle }
    private let audioSampler = AudioSampler()

    // Clipboard & Undo
    private var channelClipboard: [PatternCell]?
    private var patternClipboard: TrackerCore.Pattern?
    private var undoStack: [TrackerModule] = []
    private var redoStack: [TrackerModule] = []
    private let maxUndoDepth = 40

    // MIDI Input & Output (Clock Sync + Hardware Synth Sequencing)
    @Published var connectedMIDIDevices: [String] = []
    @Published var midiClockEnabled: Bool = false
    @Published var midiClockDestination: Int = -1
    @Published var midiSampleRoutes: [Int: MIDISampleRoute] = [:]
    var isMIDIOutActive: Bool { midiClockEnabled || !midiSampleRoutes.isEmpty }
    private let midiManager = MIDIInputManager()
    private let midiOutput = MIDIOutputManager()

    // Batch MIDI Auto-Sampler queue
    private var batchQueue: [(slotId: Int, config: SamplerConfig)] = []
    private var batchTotalCount: Int = 0

    let engine: TrackerEngine
    private var telemetryTimer: Timer?
    private static var hasLaunchedInitialTab = false

    init(loadDemo: Bool? = nil) {
        let shouldLoadDemo: Bool
        if let loadDemo {
            shouldLoadDemo = loadDemo
        } else {
            shouldLoadDemo = !Self.hasLaunchedInitialTab
            Self.hasLaunchedInitialTab = true
        }

        let initialModule = shouldLoadDemo
            ? DemoModuleFactory.makeDemoModule()
            : TrackerModule(title: "Untitled", channelCount: 4)
        self.module = initialModule
        self.engine = TrackerEngine(module: initialModule)
        self.liveSpeed = initialModule.initialSpeed
        self.liveBPM = initialModule.initialBPM
        self.totalDurationSeconds = initialModule.estimatedDurationSeconds()
        self.channelPeaks = Array(repeating: 0, count: initialModule.channelCount)
        self.channelScopes = Array(repeating: Array(repeating: 0, count: TrackerEngine.scopeSampleCount), count: initialModule.channelCount)

        do {
            try engine.startAudioGraph()
        } catch {
            statusMessage = "Audio engine failed to start: \(error.localizedDescription)"
        }

        midiManager.onSourcesChanged = { [weak self] names in
            Task { @MainActor [weak self] in
                self?.connectedMIDIDevices = names
            }
        }
        midiManager.onNoteOn = { [weak self] note, velocity in
            Task { @MainActor [weak self] in
                self?.handleMIDINoteOn(midiNote: note, velocity: velocity)
            }
        }
        midiManager.onControlChange = { [weak self] cc, value in
            Task { @MainActor [weak self] in
                self?.handleMIDIControlChange(cc: cc, value: value)
            }
        }
        midiManager.onPitchBend = { [weak self] bend in
            Task { @MainActor [weak self] in
                self?.handleMIDIPitchBend(bend: bend)
            }
        }
        midiManager.start()

        // Wire engine row events directly to hardware MIDI Out sequencer
        let midiOut = self.midiOutput
        engine.onRowTriggered = { cells, muted, solo in
            midiOut.handleRowTriggered(cells: cells, muted: muted, solo: solo)
        }

        audioSampler.onLevelUpdate = { [weak self] level in
            Task { @MainActor [weak self] in
                self?.samplerInputLevel = level
            }
        }
        audioSampler.onStateChange = { [weak self] newState in
            Task { @MainActor [weak self] in
                self?.samplerState = newState
                if newState == .recording {
                    self?.statusMessage = "Transient detected — sampling into Slot \(String(format: "%02X", self?.selectedSample ?? 1))..."
                }
            }
        }
        audioSampler.onAutoStop = { [weak self] in
            Task { @MainActor [weak self] in
                if self?.isSamplingAudio == true {
                    self?.stopAudioSampling()
                }
            }
        }

        ActiveTrackerRegistry.shared.register(self)
        startTelemetryTimer()
    }

    deinit {
        telemetryTimer?.invalidate()
        midiManager.stop()
        midiOutput.stopClock()
        engine.stopAudioGraph()
    }

    func setMIDIClock(enabled: Bool, destinationIndex: Int) {
        midiClockEnabled = enabled
        midiClockDestination = destinationIndex
        midiOutput.configureClock(enabled: enabled, destinationIndex: destinationIndex, bpm: liveBPM)
        statusMessage = enabled ? "MIDI Clock Out ON (\(liveBPM) BPM · 24 PPQN)" : "MIDI Clock Out OFF"
    }

    func setMIDISampleRoute(sampleNumber: Int, route: MIDISampleRoute?) {
        if let route {
            midiSampleRoutes[sampleNumber] = route
            statusMessage = String(format: "Sample #%02X routed to MIDI Ch %d", sampleNumber, Int(route.midiChannel) + 1)
        } else {
            midiSampleRoutes.removeValue(forKey: sampleNumber)
            statusMessage = String(format: "Cleared MIDI route for Sample #%02X", sampleNumber)
        }
        midiOutput.setRoutes(midiSampleRoutes)
    }

    /// Handle MIDI CC knobs/pedals (Mod Wheel, Volume, Pan, Sustain, Filter).
    func handleMIDIControlChange(cc: UInt8, value: UInt8) {
        guard NSApp.isActive else { return }
        switch cc {
        case 1: // Mod Wheel -> stamp 4xy Vibrato depth in Edit Mode
            if isEditMode {
                let depth = UInt8(min(15, Int(value) / 8))
                let targetRow = isPlaying ? playbackRow : cursorRow
                setCellEffect(row: targetRow, channel: cursorChannel, effect: 0x4, param: depth > 0 ? (0x40 | depth) : 0x00, recordUndo: false)
            }
        case 7: // Channel Volume -> Master Volume
            masterVolume = Float(value) / 127.0 * 1.2
        case 10: // Pan -> Stereo Separation
            stereoSeparation = Float(value) / 127.0
        case 64: // Sustain Pedal -> Toggle Edit Mode on press
            if value >= 64 {
                toggleEditMode()
            }
        case 74: // Filter Cutoff -> Toggle Amiga LED Filter
            ledFilterEnabled = value < 64
        default:
            break
        }
    }

    /// Handle MIDI Pitch Bend -> stamp 1xx (Slide Up) or 2xx (Slide Down) in Edit Mode.
    func handleMIDIPitchBend(bend: Int) {
        guard NSApp.isActive, isEditMode else { return }
        guard abs(bend) > 800 else { return }
        let speed = UInt8(max(1, min(32, abs(bend) / 256)))
        let fx: UInt8 = bend > 0 ? 0x1 : 0x2
        let targetRow = isPlaying ? playbackRow : cursorRow
        setCellEffect(row: targetRow, channel: cursorChannel, effect: fx, param: speed, recordUndo: false)
    }

    /// Receive MIDI Note-On from a connected CoreMIDI keyboard (MIDI 36 = C-1 .. 71 = B-3).
    func handleMIDINoteOn(midiNote: UInt8, velocity: UInt8) {
        // Only respond if this tab's window is active
        guard NSApp.isActive else { return }
        let noteIndex = max(0, min(35, Int(midiNote) - 36))
        let period = PeriodTable.period(forNoteIndex: noteIndex)
        playPreview(noteIndex: noteIndex, sampleNumber: selectedSample, toggleIfSameLooped: false)

        guard isEditMode else { return }
        // Real-Time Quantized Live Recording when playing + Edit Mode armed
        if isPlaying {
            let targetPat = min(module.patterns.count - 1, max(0, playbackPattern))
            let targetRow = min(63, max(0, playbackRow))
            pushUndo()
            var cell = module.patterns[targetPat][targetRow, cursorChannel]
            cell.period = period
            cell.sample = UInt8(selectedSample)
            if velocity < 120 {
                cell.effect = 0xC
                cell.effectParam = UInt8(max(1, min(64, Int(round(Double(velocity) / 127.0 * 64.0)))))
            }
            module.patterns[targetPat][targetRow, cursorChannel] = cell
            engine.syncModule(module)
            return
        }

        pushUndo()
        var cell = module.patterns[editingPatternIndex][cursorRow, cursorChannel]
        cell.period = period
        cell.sample = UInt8(selectedSample)
        if velocity < 120 {
            cell.effect = 0xC
            cell.effectParam = UInt8(max(1, min(64, Int(round(Double(velocity) / 127.0 * 64.0)))))
        }
        module.patterns[editingPatternIndex][cursorRow, cursorChannel] = cell
        engine.syncModule(module)
        advanceByEditStep()
    }

    var windowTitle: String {
        let base: String
        let trimmed = module.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            base = trimmed
        } else if let url = currentFileURL {
            base = url.deletingPathExtension().lastPathComponent
        } else {
            base = "Untitled"
        }
        return hasUnsavedChanges ? "\(base) •" : base
    }

    private func startTelemetryTimer() {
        telemetryTimer?.invalidate()
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollTelemetry()
            }
        }
    }

    private func pollTelemetry() {
        let t = engine.snapshotTelemetry()
        self.isPlaying = t.isPlaying
        self.playbackOrder = t.orderIndex
        self.playbackPattern = t.patternIndex
        self.playbackRow = t.row
        self.liveSpeed = t.speed
        self.liveBPM = t.bpm
        self.elapsedSeconds = t.elapsedSeconds
        midiOutput.updateBPM(t.bpm)
        self.channelPeaks = t.channelPeaks
        self.channelScopes = t.channelScopes
        self.masterPeakL = t.masterPeakL
        self.masterPeakR = t.masterPeakR
        if t.ledFilterEnabled != self.ledFilterEnabled {
            self.ledFilterEnabled = t.ledFilterEnabled
        }

        if t.isPlaying && followPlayhead {
            if self.selectedOrderIndex != t.orderIndex {
                self.selectedOrderIndex = t.orderIndex
            }
            if self.editingPatternIndex != t.patternIndex {
                self.editingPatternIndex = t.patternIndex
            }
        }

        // Jukebox Auto-Advance when a library track finishes its full song loop
        if t.isPlaying && autoAdvanceLibrary && currentLibraryEntryID != nil && t.songLoopCount > lastObservedSongLoopCount {
            lastObservedSongLoopCount = t.songLoopCount
            playNextLibraryTrack()
        } else {
            lastObservedSongLoopCount = t.songLoopCount
        }

        ActiveTrackerRegistry.shared.syncSummary(from: self)
    }

    // MARK: - Library / Jukebox Playback

    func playLibraryEntry(_ entry: ModuleFileMetadata) {
        openMod(from: entry.url)
        currentLibraryEntryID = entry.id
        lastObservedSongLoopCount = 0
        playSong()
    }

    func enqueueTrack(_ entry: ModuleFileMetadata, playNext: Bool = false) {
        if playNext {
            playQueue.insert(entry, at: 0)
            statusMessage = "Queued next: \(entry.title)"
        } else {
            playQueue.append(entry)
            statusMessage = "Added to queue: \(entry.title) (\(playQueue.count) up next)"
        }
    }

    func removeFromQueue(at index: Int) {
        guard index >= 0 && index < playQueue.count else { return }
        playQueue.remove(at: index)
    }

    func clearQueue() {
        playQueue.removeAll()
    }

    func playNextLibraryTrack() {
        // Play from Up Next queue first if non-empty
        if !playQueue.isEmpty {
            let next = playQueue.removeFirst()
            playLibraryEntry(next)
            return
        }

        let list = SongLibraryManager.shared.filteredTracks
        guard !list.isEmpty else { return }
        if shuffleLibrary && list.count > 1 {
            let candidates = list.filter { $0.id != currentLibraryEntryID }
            if let pick = candidates.randomElement() {
                playLibraryEntry(pick)
                return
            }
        }
        if let cur = currentLibraryEntryID, let idx = list.firstIndex(where: { $0.id == cur }) {
            let nextIdx = (idx + 1) % list.count
            playLibraryEntry(list[nextIdx])
        } else {
            playLibraryEntry(list[0])
        }
    }

    func playPreviousLibraryTrack() {
        let list = SongLibraryManager.shared.filteredTracks
        guard !list.isEmpty else { return }
        if let cur = currentLibraryEntryID, let idx = list.firstIndex(where: { $0.id == cur }) {
            let prevIdx = (idx - 1 + list.count) % list.count
            playLibraryEntry(list[prevIdx])
        } else {
            playLibraryEntry(list[0])
        }
    }

    // MARK: - Toolbar Mode

    func toggleToolbarMode() {
        resignTextFieldFocus()
        isToolbarMode.toggle()
        statusMessage = isToolbarMode ? "Toolbar Mode" : "Restored full studio workspace"
    }

    func toggleToolbarPinned() {
        isToolbarPinned.toggle()
        statusMessage = isToolbarPinned ? "Toolbar pinned on top" : "Toolbar unpinned"
    }

    /// Context-aware next: steps to next Library/Queue track when available, otherwise next song order.
    func playNextTrackOrOrder() {
        if !playQueue.isEmpty || (currentLibraryEntryID != nil && !SongLibraryManager.shared.filteredTracks.isEmpty) {
            playNextLibraryTrack()
        } else if module.orders.count > 1 {
            let nextOrder = (selectedOrderIndex + 1) % module.orders.count
            selectOrder(nextOrder)
        }
    }

    /// Context-aware previous: steps to previous Library track when available, otherwise previous song order.
    func playPreviousTrackOrOrder() {
        if currentLibraryEntryID != nil && !SongLibraryManager.shared.filteredTracks.isEmpty {
            playPreviousLibraryTrack()
        } else if module.orders.count > 1 {
            let prevOrder = (selectedOrderIndex - 1 + module.orders.count) % module.orders.count
            selectOrder(prevOrder)
        }
    }

    // MARK: - Computed Helpers

    var currentPattern: TrackerCore.Pattern {
        guard editingPatternIndex >= 0 && editingPatternIndex < module.patterns.count else {
            return TrackerCore.Pattern(channelCount: module.channelCount)
        }
        return module.patterns[editingPatternIndex]
    }

    var currentCell: PatternCell {
        currentPattern[cursorRow, cursorChannel]
    }

    var currentSampleObj: Sample {
        module.sample(number: selectedSample) ?? Sample(id: selectedSample)
    }

    var effectHintText: String {
        EffectReference.describe(effect: currentCell.effect, param: currentCell.effectParam)
    }

    var formattedElapsedTime: String {
        Self.formatClock(elapsedSeconds)
    }

    var formattedTotalTime: String {
        Self.formatClock(totalDurationSeconds)
    }

    private static func formatClock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    func refreshDuration() {
        totalDurationSeconds = module.estimatedDurationSeconds()
    }

    func applyHardwareProfile(_ profile: AmigaHardwareProfile) {
        hardwareProfile = profile
        stereoSeparation = profile.defaultStereoSeparation
        linearInterpolation = profile.defaultLinearInterpolation
        engine.setHardwareProfile(profile)
        statusMessage = "Hardware profile: \(profile.rawValue)"
    }

    var selectionBounds: (rows: ClosedRange<Int>, channels: ClosedRange<Int>)? {
        guard let aRow = selectionAnchorRow, let aCh = selectionAnchorChannel else { return nil }
        return (min(aRow, cursorRow)...max(aRow, cursorRow), min(aCh, cursorChannel)...max(aCh, cursorChannel))
    }

    func isCellInSelection(row: Int, channel: Int) -> Bool {
        guard let b = selectionBounds else { return false }
        return b.rows.contains(row) && b.channels.contains(channel)
    }

    func clearSelection() {
        selectionAnchorRow = nil
        selectionAnchorChannel = nil
    }

    // MARK: - Transport Controls

    func togglePlaySong() {
        if isPlaying {
            stop()
        } else {
            // In Library Mode, if the currently loaded song isn't in the active filtered list
            // (e.g. you just clicked Favorites or a Playlist), start playing straight from that list!
            if workspaceMode == .library {
                let list = SongLibraryManager.shared.filteredTracks
                if !list.isEmpty {
                    let isCurrentInList = currentLibraryEntryID.map { id in list.contains { $0.id == id } } ?? false
                    if !isCurrentInList {
                        let pick = shuffleLibrary ? (list.randomElement() ?? list[0]) : list[0]
                        playLibraryEntry(pick)
                        return
                    }
                }
            }
            playSong()
        }
    }

    func playSong() {
        ActiveTrackerRegistry.shared.setActive(self)
        engine.syncModule(module)
        engine.play(fromOrder: selectedOrderIndex, patternOnly: false)
        midiOutput.startClock(bpm: module.initialBPM)
        statusMessage = "Playing song from order \(String(format: "%02X", selectedOrderIndex))"
    }

    func playPattern() {
        ActiveTrackerRegistry.shared.setActive(self)
        engine.syncModule(module)
        engine.play(patternOnly: true, patternIndex: editingPatternIndex)
        midiOutput.startClock(bpm: liveBPM)
        statusMessage = "Looping pattern \(String(format: "%02X", editingPatternIndex))"
    }

    func stop() {
        engine.stop()
        midiOutput.stopClock()
        statusMessage = "Stopped"
    }

    /// Click any row number (00..3F) to scrub playback (or cursor) straight to that row.
    func scrubToRow(_ row: Int) {
        let clamped = max(0, min(63, row))
        cursorRow = clamped
        if isPlaying {
            engine.scrubToRow(clamped)
            statusMessage = String(format: "Scrubbed playhead to row %02X", clamped)
        }
    }

    /// Toggle a 16-row bar loop around the current row (00..0F, 10..1F, 20..2F, 30..3F).
    func toggleBarLoop() {
        if barLoopRange != nil {
            barLoopRange = nil
            engine.setRowLoopRange(nil)
            statusMessage = "Bar Loop OFF"
        } else {
            let anchor = isPlaying ? playbackRow : cursorRow
            let barStart = (anchor / 16) * 16
            let range = barStart...(barStart + 15)
            barLoopRange = range
            engine.setRowLoopRange(range)
            statusMessage = String(format: "Bar Loop ON (rows %02X–%02X)", range.lowerBound, range.upperBound)
        }
    }

    /// Normalized per-channel note activity (0...1) for the Song Order minimap.
    func patternChannelActivity(patternIndex: Int) -> [Double] {
        guard patternIndex >= 0 && patternIndex < module.patterns.count else { return [] }
        let pat = module.patterns[patternIndex]
        return (0..<pat.channelCount).map { ch in
            var activeRows = 0
            for r in 0..<64 where pat[r, ch].period > 0 {
                activeRows += 1
            }
            return min(1.0, Double(activeRows) / 16.0)
        }
    }

    func setPatternLabel(_ label: String?, forPattern patternIndex: Int) {
        if let label, !label.trimmingCharacters(in: .whitespaces).isEmpty {
            patternLabels[patternIndex] = label
        } else {
            patternLabels.removeValue(forKey: patternIndex)
        }
    }

    func toggleEditMode() {
        isEditMode.toggle()
        statusMessage = isEditMode
            ? "Edit Mode ON — Play notes on QWERTY keyboard or enter hex digits"
            : "Edit Mode OFF"
    }

    // MARK: - Undo / Redo

    private func pushUndo() {
        undoStack.append(module)
        if undoStack.count > maxUndoDepth {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
        hasUnsavedChanges = true
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(module)
        module = prev
        sanitizeIndices()
        engine.syncModule(module)
        statusMessage = "Undo"
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(module)
        module = next
        sanitizeIndices()
        engine.syncModule(module)
        statusMessage = "Redo"
    }

    // MARK: - Module & Channel Management

    func setChannelCount(_ count: Int) {
        guard count != module.channelCount else { return }
        pushUndo()
        module.setChannelCount(count)
        cursorChannel = min(cursorChannel, count - 1)
        mutedChannels = mutedChannels.filter { $0 < count }
        soloChannels = soloChannels.filter { $0 < count }
        engine.syncModule(module)
        engine.setMutedChannels(mutedChannels)
        engine.setSoloChannels(soloChannels)
        statusMessage = "Switched to \(count) channels (\(module.formatTag.rawValue))"
    }

    func toggleMute(channel: Int) {
        if mutedChannels.contains(channel) {
            mutedChannels.remove(channel)
        } else {
            mutedChannels.insert(channel)
        }
        engine.setMutedChannels(mutedChannels)
    }

    func toggleSolo(channel: Int) {
        if soloChannels.contains(channel) {
            soloChannels.remove(channel)
        } else {
            soloChannels.insert(channel)
        }
        engine.setSoloChannels(soloChannels)
    }

    func unmuteAll() {
        mutedChannels.removeAll()
        soloChannels.removeAll()
        engine.setMutedChannels(mutedChannels)
        engine.setSoloChannels(soloChannels)
    }

    func updateInitialBPM(_ newBPM: Int) {
        let clamped = max(32, min(255, newBPM))
        module.initialBPM = clamped
        liveBPM = clamped
        engine.syncModule(module)
        engine.setBPM(clamped)
    }

    func updateInitialSpeed(_ newSpeed: Int) {
        let clamped = max(1, min(31, newSpeed))
        module.initialSpeed = clamped
        liveSpeed = clamped
        engine.syncModule(module)
        engine.setSpeed(clamped)
    }

    // MARK: - Order & Pattern Sequencer

    func selectOrder(_ index: Int) {
        guard index >= 0 && index < module.orders.count else { return }
        selectedOrderIndex = index
        editingPatternIndex = module.orders[index]
        if isPlaying {
            engine.setPosition(order: index, row: 0)
        }
    }

    func setOrderPattern(orderIndex: Int, patternIndex: Int) {
        guard orderIndex >= 0 && orderIndex < module.orders.count else { return }
        let clampedPat = max(0, min(127, patternIndex))
        pushUndo()
        while module.patterns.count <= clampedPat {
            module.patterns.append(Pattern(channelCount: module.channelCount))
        }
        module.orders[orderIndex] = clampedPat
        if orderIndex == selectedOrderIndex {
            editingPatternIndex = clampedPat
        }
        engine.syncModule(module)
    }

    func insertOrderEntry(duplicateCurrent: Bool = false) {
        guard module.orders.count < TrackerModule.maxOrders else { return }
        pushUndo()
        let newPatIdx: Int
        if duplicateCurrent {
            newPatIdx = module.patterns.count
            module.patterns.append(currentPattern)
        } else {
            newPatIdx = module.patterns.count
            module.patterns.append(Pattern(channelCount: module.channelCount))
        }
        let insertAt = min(module.orders.count, selectedOrderIndex + 1)
        module.orders.insert(newPatIdx, at: insertAt)
        selectedOrderIndex = insertAt
        editingPatternIndex = newPatIdx
        engine.syncModule(module)
        statusMessage = duplicateCurrent
            ? "Duplicated pattern to \(String(format: "%02X", newPatIdx))"
            : "Inserted new pattern \(String(format: "%02X", newPatIdx))"
    }

    func removeSelectedOrderEntry() {
        guard module.orders.count > 1 else { return }
        pushUndo()
        module.orders.remove(at: selectedOrderIndex)
        selectedOrderIndex = min(selectedOrderIndex, module.orders.count - 1)
        editingPatternIndex = module.orders[selectedOrderIndex]
        engine.syncModule(module)
    }

    func moveSelectedOrderEntry(delta: Int) {
        let target = selectedOrderIndex + delta
        guard target >= 0 && target < module.orders.count else { return }
        pushUndo()
        module.orders.swapAt(selectedOrderIndex, target)
        selectedOrderIndex = target
        editingPatternIndex = module.orders[target]
        engine.syncModule(module)
    }

    // MARK: - Pattern Editing & Navigation

    func moveCursor(dRow: Int = 0, dCol: Int = 0, extendSelection: Bool = false) {
        if extendSelection {
            if selectionAnchorRow == nil {
                selectionAnchorRow = cursorRow
                selectionAnchorChannel = cursorChannel
            }
        } else {
            clearSelection()
        }
        if dRow != 0 {
            cursorRow = (cursorRow + dRow + 64) % 64
        }
        if dCol != 0 {
            let subCount = PatternSubColumn.allCases.count
            let totalSubCols = module.channelCount * subCount
            var flat = cursorChannel * subCount + cursorSubColumn.rawValue + dCol
            flat = ((flat % totalSubCols) + totalSubCols) % totalSubCols
            cursorChannel = flat / subCount
            cursorSubColumn = PatternSubColumn(rawValue: flat % subCount) ?? .note
        }
    }

    func jumpChannel(delta: Int) {
        let count = module.channelCount
        cursorChannel = ((cursorChannel + delta) % count + count) % count
        cursorSubColumn = .note
    }

    func resignTextFieldFocus() {
        if let window = NSApp.keyWindow, window.firstResponder is NSTextView {
            window.makeFirstResponder(nil)
        }
    }

    func focusPane(_ pane: TrackerFocusPane) {
        focusedPane = pane
        resignTextFieldFocus()
    }

    func selectCell(row: Int, channel: Int, subColumn: PatternSubColumn = .note) {
        focusedPane = .pattern
        resignTextFieldFocus()
        cursorRow = max(0, min(63, row))
        cursorChannel = max(0, min(module.channelCount - 1, channel))
        cursorSubColumn = subColumn
    }

    /// Directly set the effect command and parameter on a specific cell (used by the interactive Effect Picker).
    func setCellEffect(row: Int, channel: Int, effect: UInt8, param: UInt8, recordUndo: Bool = true) {
        guard editingPatternIndex >= 0 && editingPatternIndex < module.patterns.count,
              row >= 0 && row < 64,
              channel >= 0 && channel < module.channelCount else { return }
        if recordUndo {
            pushUndo()
        }
        var cell = module.patterns[editingPatternIndex][row, channel]
        cell.effect = effect & 0x0F
        cell.effectParam = param
        module.patterns[editingPatternIndex][row, channel] = cell
        engine.syncModule(module)
        statusMessage = EffectReference.describe(effect: cell.effect, param: cell.effectParam)
    }

    /// Directly set the sample number on a specific cell (used by the inline Sample Picker).
    func setCellSample(row: Int, channel: Int, sampleNumber: UInt8) {
        guard editingPatternIndex >= 0 && editingPatternIndex < module.patterns.count,
              row >= 0 && row < 64,
              channel >= 0 && channel < module.channelCount else { return }
        pushUndo()
        var cell = module.patterns[editingPatternIndex][row, channel]
        cell.sample = min(31, sampleNumber)
        module.patterns[editingPatternIndex][row, channel] = cell
        if sampleNumber > 0 {
            selectedSample = Int(sampleNumber)
        }
        engine.syncModule(module)
    }

    /// Directly set the note period (and optionally sample) on a specific cell (used by the inline Note Piano).
    func setCellNote(row: Int, channel: Int, period: UInt16, sampleNumber: UInt8? = nil) {
        guard editingPatternIndex >= 0 && editingPatternIndex < module.patterns.count,
              row >= 0 && row < 64,
              channel >= 0 && channel < module.channelCount else { return }
        pushUndo()
        var cell = module.patterns[editingPatternIndex][row, channel]
        cell.period = period
        if period > 0 {
            let smp = sampleNumber ?? (cell.sample > 0 ? cell.sample : UInt8(selectedSample))
            cell.sample = smp
            engine.triggerPreviewNote(period: period, sampleNumber: Int(smp))
        }
        module.patterns[editingPatternIndex][row, channel] = cell
        engine.syncModule(module)
    }

    func enterNote(semitoneOffsetFromBaseOctave offset: Int) {
        let noteIndex = (baseOctave - 1) * 12 + offset
        guard noteIndex >= 0 && noteIndex < 48 else { return }
        let period = PeriodTable.period(forNoteIndex: noteIndex)

        // Always audition live & light up the piano!
        playPreview(noteIndex: min(35, noteIndex), sampleNumber: selectedSample, toggleIfSameLooped: !isEditMode)

        guard isEditMode else { return }

        // Real-Time Quantized Live Recording when playing + Edit Mode armed!
        if isPlaying {
            let targetPat = min(module.patterns.count - 1, max(0, playbackPattern))
            let targetRow = min(63, max(0, playbackRow))
            pushUndo()
            var cell = module.patterns[targetPat][targetRow, cursorChannel]
            cell.period = period
            cell.sample = UInt8(selectedSample)
            module.patterns[targetPat][targetRow, cursorChannel] = cell
            engine.syncModule(module)
            return
        }

        pushUndo()
        var cell = module.patterns[editingPatternIndex][cursorRow, cursorChannel]
        cell.period = period
        cell.sample = UInt8(selectedSample)
        module.patterns[editingPatternIndex][cursorRow, cursorChannel] = cell
        engine.syncModule(module)
        advanceByEditStep()
    }

    func enterHexDigit(_ nibble: UInt8) {
        guard isEditMode else { return }
        pushUndo()
        var cell = module.patterns[editingPatternIndex][cursorRow, cursorChannel]

        switch cursorSubColumn {
        case .note:
            return
        case .sampleHigh:
            let newVal = min(31, Int((nibble << 4) | (cell.sample & 0x0F)))
            cell.sample = UInt8(newVal)
            cursorSubColumn = .sampleLow
        case .sampleLow:
            let newVal = min(31, Int((cell.sample & 0xF0) | (nibble & 0x0F)))
            cell.sample = UInt8(newVal)
            advanceByEditStep()
            cursorSubColumn = .sampleHigh
        case .effectCmd:
            cell.effect = nibble & 0x0F
            cursorSubColumn = .effectHigh
        case .effectHigh:
            cell.effectParam = (nibble << 4) | (cell.effectParam & 0x0F)
            cursorSubColumn = .effectLow
        case .effectLow:
            cell.effectParam = (cell.effectParam & 0xF0) | (nibble & 0x0F)
            advanceByEditStep()
            cursorSubColumn = .effectCmd
        }

        module.patterns[editingPatternIndex][cursorRow, cursorChannel] = cell
        engine.syncModule(module)
    }

    func clearCurrentField(entireCell: Bool = false) {
        guard isEditMode else { return }
        pushUndo()
        var cell = module.patterns[editingPatternIndex][cursorRow, cursorChannel]
        if entireCell {
            cell = .empty
        } else {
            switch cursorSubColumn {
            case .note:
                cell.period = 0
                cell.sample = 0
            case .sampleHigh, .sampleLow:
                cell.sample = 0
            case .effectCmd, .effectHigh, .effectLow:
                cell.effect = 0
                cell.effectParam = 0
            }
        }
        module.patterns[editingPatternIndex][cursorRow, cursorChannel] = cell
        engine.syncModule(module)
        advanceByEditStep()
    }

    func insertRowInChannel() {
        guard isEditMode else { return }
        pushUndo()
        for r in stride(from: 63, through: cursorRow + 1, by: -1) {
            module.patterns[editingPatternIndex][r, cursorChannel] = module.patterns[editingPatternIndex][r - 1, cursorChannel]
        }
        module.patterns[editingPatternIndex][cursorRow, cursorChannel] = .empty
        engine.syncModule(module)
    }

    func deleteRowInChannel() {
        guard isEditMode else { return }
        pushUndo()
        for r in cursorRow..<63 {
            module.patterns[editingPatternIndex][r, cursorChannel] = module.patterns[editingPatternIndex][r + 1, cursorChannel]
        }
        module.patterns[editingPatternIndex][63, cursorChannel] = .empty
        engine.syncModule(module)
    }

    func copyCurrentChannel() {
        channelClipboard = (0..<64).map { currentPattern[$0, cursorChannel] }
        statusMessage = "Copied Channel \(cursorChannel + 1)"
    }

    func pasteIntoCurrentChannel() {
        guard let clip = channelClipboard, clip.count == 64 else { return }
        pushUndo()
        for r in 0..<64 {
            module.patterns[editingPatternIndex][r, cursorChannel] = clip[r]
        }
        engine.syncModule(module)
        statusMessage = "Pasted into Channel \(cursorChannel + 1)"
    }

    func copyCurrentPattern() {
        patternClipboard = currentPattern
        statusMessage = "Copied Pattern \(String(format: "%02X", editingPatternIndex))"
    }

    func pasteIntoCurrentPattern() {
        guard var clip = patternClipboard else { return }
        pushUndo()
        clip.resizeChannels(to: module.channelCount)
        module.patterns[editingPatternIndex] = clip
        engine.syncModule(module)
        statusMessage = "Pasted into Pattern \(String(format: "%02X", editingPatternIndex))"
    }

    func clearCurrentPattern() {
        pushUndo()
        module.patterns[editingPatternIndex].clear()
        engine.syncModule(module)
        statusMessage = "Cleared Pattern \(String(format: "%02X", editingPatternIndex))"
    }

    func transposeChannel(semitones: Int) {
        pushUndo()
        let rows: ClosedRange<Int> = selectionBounds?.rows ?? 0...63
        let channels: ClosedRange<Int> = selectionBounds?.channels ?? cursorChannel...cursorChannel
        for ch in channels {
            for r in rows {
                var cell = module.patterns[editingPatternIndex][r, ch]
                if cell.period > 0, let idx = PeriodTable.nearestNoteIndex(forPeriod: cell.period) {
                    let newIdx = max(0, min(35, idx + semitones))
                    cell.period = PeriodTable.period(forNoteIndex: newIdx)
                    module.patterns[editingPatternIndex][r, ch] = cell
                }
            }
        }
        engine.syncModule(module)
        statusMessage = "Transposed by \(semitones > 0 ? "+\(semitones)" : "\(semitones)") st"
    }

    /// Smoothly interpolate effect parameters (or notes) across the selected row range.
    func interpolateSelection() {
        guard let bounds = selectionBounds, bounds.rows.upperBound - bounds.rows.lowerBound >= 2 else {
            statusMessage = "Select 3+ rows with Shift+Up/Down first, then click Interp (Cmd+I)"
            return
        }
        pushUndo()
        let startRow = bounds.rows.lowerBound
        let endRow = bounds.rows.upperBound
        let span = Double(endRow - startRow)
        var interpolatedCount = 0

        for ch in bounds.channels {
            let first = module.patterns[editingPatternIndex][startRow, ch]
            let last = module.patterns[editingPatternIndex][endRow, ch]

            // Case 1: Both endpoints share the same effect (e.g. C00 -> C40, 800 -> 8FF, 900 -> 920)
            let hasStartFx = !(first.effect == 0 && first.effectParam == 0)
            let hasEndFx = !(last.effect == 0 && last.effectParam == 0)
            if hasStartFx && hasEndFx && first.effect == last.effect {
                let fx = first.effect
                let v0 = Double(first.effectParam)
                let v1 = Double(last.effectParam)
                for r in (startRow + 1)..<endRow {
                    let t = Double(r - startRow) / span
                    var cell = module.patterns[editingPatternIndex][r, ch]
                    cell.effect = fx
                    cell.effectParam = UInt8(clamping: Int(round(v0 + (v1 - v0) * t)))
                    module.patterns[editingPatternIndex][r, ch] = cell
                    interpolatedCount += 1
                }
            } else if first.period > 0 && last.period > 0,
                      let n0 = PeriodTable.nearestNoteIndex(forPeriod: first.period),
                      let n1 = PeriodTable.nearestNoteIndex(forPeriod: last.period) {
                // Case 2: Interpolate note pitches linearly
                for r in (startRow + 1)..<endRow {
                    let t = Double(r - startRow) / span
                    let idx = max(0, min(35, Int(round(Double(n0) + Double(n1 - n0) * t))))
                    var cell = module.patterns[editingPatternIndex][r, ch]
                    cell.period = PeriodTable.period(forNoteIndex: idx)
                    if cell.sample == 0 { cell.sample = first.sample }
                    module.patterns[editingPatternIndex][r, ch] = cell
                    interpolatedCount += 1
                }
            }
        }
        engine.syncModule(module)
        statusMessage = interpolatedCount > 0
            ? "Interpolated \(interpolatedCount) cells across rows \(String(format: "%02X..%02X", startRow, endRow))"
            : "Endpoints need matching effects (e.g. C00 → C40) or notes to interpolate"
    }

    /// Generate classic Amiga ProTracker decaying volume echoes (Cxx) on empty rows.
    func applyChannelEcho(sourceChannel: Int, targetChannel: Int, delayRows: Int, taps: Int, decay: Double) {
        guard editingPatternIndex >= 0 && editingPatternIndex < module.patterns.count else { return }
        pushUndo()
        let rows = selectionBounds?.rows ?? 0...63
        let snapshot = module.patterns[editingPatternIndex]
        var written = 0

        for r in rows {
            let src = snapshot[r, sourceChannel]
            guard src.period > 0 else { continue }
            let smpNum = src.sample > 0 ? Int(src.sample) : selectedSample
            let baseVol: Double
            if src.effect == 0xC {
                baseVol = Double(min(64, Int(src.effectParam)))
            } else {
                baseVol = Double(module.sample(number: smpNum)?.volume ?? 64)
            }

            var vol = baseVol
            for tap in 1...taps {
                vol *= decay
                let dstRow = r + tap * delayRows
                guard dstRow < 64 else { break }
                let existing = module.patterns[editingPatternIndex][dstRow, targetChannel]
                // Never overwrite existing notes!
                guard existing.period == 0 else { continue }
                let echoVol = UInt8(max(2, min(64, Int(round(vol)))))
                module.patterns[editingPatternIndex][dstRow, targetChannel] = PatternCell(
                    period: src.period,
                    sample: UInt8(smpNum),
                    effect: 0xC,
                    effectParam: echoVol
                )
                written += 1
            }
        }
        engine.syncModule(module)
        statusMessage = "Generated \(written) echo notes on CH \(targetChannel + 1)"
    }

    /// Stamp a classic 1-channel Amiga 0xy chiptune arpeggio chord.
    func stampArpeggioChord(row: Int, channel: Int, rootNoteIndex: Int, arpParam: UInt8) {
        pushUndo()
        let period = PeriodTable.period(forNoteIndex: max(0, min(35, rootNoteIndex)))
        module.patterns[editingPatternIndex][row, channel] = PatternCell(
            period: period,
            sample: UInt8(selectedSample),
            effect: 0x0,
            effectParam: arpParam
        )
        engine.triggerPreviewNote(period: period, sampleNumber: selectedSample)
        engine.syncModule(module)
        statusMessage = String(format: "Stamped %@ + 0%02X arpeggio on CH %02d", PeriodTable.noteString(forNoteIndex: rootNoteIndex), arpParam, channel + 1)
    }

    /// Stamp a multi-channel chord across adjacent channels starting at startChannel.
    func stampSpreadChord(row: Int, startChannel: Int, rootNoteIndex: Int, semitones: [Int]) {
        pushUndo()
        var stamped = 0
        for (i, offset) in semitones.enumerated() {
            let ch = startChannel + i
            guard ch < module.channelCount else { break }
            let noteIdx = max(0, min(35, rootNoteIndex + offset))
            let period = PeriodTable.period(forNoteIndex: noteIdx)
            module.patterns[editingPatternIndex][row, ch] = PatternCell(
                period: period,
                sample: UInt8(selectedSample),
                effect: 0,
                effectParam: 0
            )
            stamped += 1
        }
        let rootPeriod = PeriodTable.period(forNoteIndex: max(0, min(35, rootNoteIndex)))
        engine.triggerPreviewNote(period: rootPeriod, sampleNumber: selectedSample)
        engine.syncModule(module)
        statusMessage = "Spread \(stamped)-note chord across CH \(startChannel + 1)–\(startChannel + stamped)"
    }

    private func advanceByEditStep() {
        if editStep > 0 {
            cursorRow = (cursorRow + editStep) % 64
        }
    }

    // MARK: - Sample Management

    func playPreview(noteIndex: Int, sampleNumber: Int? = nil, toggleIfSameLooped: Bool = true) {
        let smpNum = sampleNumber ?? selectedSample
        guard let smp = module.sample(number: smpNum), !smp.isEmpty else {
            stopPreview()
            return
        }

        // Second press on a currently-playing looped sample stops playback!
        if toggleIfSameLooped && isPreviewLoopedPlaying && activePreviewSampleId == smpNum && activePreviewNoteIndex == noteIndex {
            stopPreview()
            return
        }

        previewHighlightWorkItem?.cancel()
        let clampedIdx = max(0, min(35, noteIndex))
        let period = PeriodTable.period(forNoteIndex: clampedIdx)
        engine.triggerPreviewNote(period: period, sampleNumber: smpNum)
        activePreviewNoteIndex = clampedIdx
        activePreviewSampleId = smpNum

        if smp.isLooped {
            isPreviewLoopedPlaying = true
        } else {
            isPreviewLoopedPlaying = false
            // Flash the piano key briefly for one-shot samples
            let item = DispatchWorkItem { [weak self] in
                self?.activePreviewNoteIndex = nil
                self?.activePreviewSampleId = nil
            }
            previewHighlightWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: item)
        }
    }

    func stopPreview() {
        previewHighlightWorkItem?.cancel()
        previewHighlightWorkItem = nil
        engine.stopPreviewNote()
        activePreviewNoteIndex = nil
        activePreviewSampleId = nil
        isPreviewLoopedPlaying = false
    }

    func auditionSelectedSample(toggleIfLooped: Bool = false) {
        if toggleIfLooped && isPreviewLoopedPlaying {
            stopPreview()
            return
        }
        let noteIdx = (baseOctave - 1) * 12
        playPreview(noteIndex: noteIdx, sampleNumber: selectedSample, toggleIfSameLooped: toggleIfLooped)
    }

    func updateSelectedSample(_ transform: (inout Sample) -> Void) {
        let idx = selectedSample - 1
        guard idx >= 0 && idx < module.samples.count else { return }
        transform(&module.samples[idx])
        engine.syncModule(module)
    }

    func generateSynthSample(_ waveform: SynthWaveform) {
        let idx = selectedSample - 1
        guard idx >= 0 && idx < module.samples.count else { return }
        pushUndo()
        module.samples[idx] = SampleLoader.generate(waveform: waveform, slotId: selectedSample)
        engine.syncModule(module)
        auditionSelectedSample()
        statusMessage = "Generated \(waveform.rawValue) in Sample \(String(format: "%02X", selectedSample))"
    }

    func loadLibraryPreset(_ preset: AmigaLibraryPreset) {
        let idx = selectedSample - 1
        guard idx >= 0 && idx < module.samples.count else { return }
        pushUndo()
        module.samples[idx] = preset.makeSample(slotId: selectedSample)
        engine.syncModule(module)
        auditionSelectedSample()
        statusMessage = "Loaded \(preset.rawValue) into Sample \(String(format: "%02X", selectedSample))"
    }

    func applySampleDSP(_ label: String, _ transform: (inout Sample) -> Void) {
        let idx = selectedSample - 1
        guard idx >= 0 && idx < module.samples.count, !module.samples[idx].isEmpty else { return }
        pushUndo()
        transform(&module.samples[idx])
        engine.syncModule(module)
        auditionSelectedSample()
        statusMessage = "Sample \(String(format: "%02X", selectedSample)): \(label)"
    }

    /// Ensure the selected sample has a drawable looped chip buffer (64 bytes if empty).
    func ensureDrawableSampleBuffer() {
        let idx = selectedSample - 1
        guard idx >= 0 && idx < module.samples.count else { return }
        if module.samples[idx].isEmpty {
            pushUndo()
            module.samples[idx] = Sample(
                id: selectedSample,
                name: String(format: "Chip Wave %02X", selectedSample),
                data: Array(repeating: 0, count: 64),
                finetune: 0,
                volume: 60,
                loopStart: 0,
                loopLength: 64
            )
            engine.syncModule(module)
        }
    }

    /// Paint a stroke onto the selected sample's 8-bit PCM buffer (ProTracker Draw Wave).
    func paintSampleWaveform(fromIndex: Int, toIndex: Int, fromValue: Int8, toValue: Int8) {
        let idx = selectedSample - 1
        guard idx >= 0 && idx < module.samples.count, !module.samples[idx].data.isEmpty else { return }
        let count = module.samples[idx].data.count
        let a = max(0, min(count - 1, fromIndex))
        let b = max(0, min(count - 1, toIndex))
        if a == b {
            module.samples[idx].data[a] = toValue
        } else {
            let step = a < b ? 1 : -1
            let span = Double(abs(b - a))
            var i = a
            while true {
                let t = Double(abs(i - a)) / span
                let interp = Double(fromValue) + (Double(toValue) - Double(fromValue)) * t
                module.samples[idx].data[i] = Int8(clamping: Int(round(interp)))
                if i == b { break }
                i += step
            }
        }
        engine.syncModule(module)
    }

    /// Start sampling from a hardware synth / audio interface / mic with custom configuration.
    func startAudioSampling(config: SamplerConfig) {
        statusMessage = "Arming audio sampler..."
        audioSampler.requestPermissionAndStart(config: config) { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch result {
                case .success(let state):
                    self.samplerState = state
                    self.statusMessage = state == .waitingForTrigger
                        ? "Armed (Slot \(String(format: "%02X", self.selectedSample))) — play a note on your synth!"
                        : "Sampling into Slot \(String(format: "%02X", self.selectedSample))..."
                case .failure(let error):
                    self.samplerState = .idle
                    self.statusMessage = error.localizedDescription
                }
            }
        }
    }

    func stopAudioSampling() {
        samplerState = .idle
        samplerInputLevel = 0
        if let recorded = audioSampler.stopRecording(slotId: selectedSample) {
            pushUndo()
            module.samples[selectedSample - 1] = recorded
            engine.syncModule(module)
            if batchQueue.isEmpty {
                auditionSelectedSample()
                statusMessage = "Sampled \"\(recorded.name)\" (\(recorded.data.count) B, 8-bit PCM)"
            }
        } else if batchQueue.isEmpty {
            statusMessage = "No audio captured — check input device & level"
        }

        // Advance Multi-Note / Drum-Kit batch queue if active
        if !batchQueue.isEmpty {
            let next = batchQueue.removeFirst()
            let doneCount = batchTotalCount - batchQueue.count
            selectedSample = next.slotId
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self else { return }
                self.statusMessage = "Batch sampling \(doneCount)/\(self.batchTotalCount) into Slot \(String(format: "%02X", next.slotId))..."
                self.startAudioSampling(config: next.config)
            }
        } else if batchTotalCount > 0 {
            let total = batchTotalCount
            batchTotalCount = 0
            statusMessage = "Batch sampled \(total) synth notes into consecutive slots!"
        }
    }

    /// Multi-Note / Drum-Kit Auto-Sampler: triggers consecutive MIDI notes and fills consecutive sample slots.
    func startBatchMIDISampling(baseConfig: SamplerConfig, count: Int, semitoneStep: Int) {
        let clampedCount = max(2, min(8, count))
        var jobs: [(slotId: Int, config: SamplerConfig)] = []
        for i in 0..<clampedCount {
            let slot = selectedSample + i
            guard slot <= TrackerModule.maxSamples else { break }
            var cfg = baseConfig
            cfg.midiNote = UInt8(min(127, Int(baseConfig.midiNote) + i * semitoneStep))
            cfg.maxDurationSeconds = max(0.4, min(4.0, baseConfig.maxDurationSeconds))
            jobs.append((slotId: slot, config: cfg))
        }
        guard let first = jobs.first else { return }
        batchTotalCount = jobs.count
        batchQueue = Array(jobs.dropFirst())
        selectedSample = first.slotId
        statusMessage = "Batch sampling 1/\(batchTotalCount) into Slot \(String(format: "%02X", first.slotId))..."
        startAudioSampling(config: first.config)
    }

    func importSamplePanel() {
        let panel = NSOpenPanel()
        panel.title = "Import Audio Sample (.wav, .aiff, .iff)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [
            .wav, .aiff, .audio,
            UTType(filenameExtension: "iff") ?? .data,
            UTType(filenameExtension: "8svx") ?? .data
        ]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importSample(from: url, intoSlot: selectedSample)
    }

    func importSample(from url: URL, intoSlot slotId: Int) {
        guard slotId >= 1 && slotId <= TrackerModule.maxSamples else { return }
        do {
            pushUndo()
            let sample = try SampleLoader.load(from: url, slotId: slotId)
            module.samples[slotId - 1] = sample
            selectedSample = slotId
            engine.syncModule(module)
            auditionSelectedSample()
            statusMessage = "Loaded \"\(sample.name)\" into Slot \(String(format: "%02X", slotId)) (\(sample.data.count) B)"
        } catch {
            statusMessage = "Sample import failed: \(error.localizedDescription)"
        }
    }

    func exportSampleWAVPanel(slotId: Int) {
        guard let smp = module.sample(number: slotId), !smp.isEmpty else {
            statusMessage = "Sample slot is empty"
            return
        }
        let panel = NSSavePanel()
        panel.title = "Export Sample as WAV (16,574 Hz, 16-bit Mono)"
        let safeName = smp.name.isEmpty ? String(format: "Sample_%02X", slotId) : smp.name.replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = safeName.hasSuffix(".wav") ? safeName : "\(safeName).wav"
        panel.allowedContentTypes = [.wav]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try AudioExporter.exportSampleWAV(sample: smp, to: url)
            statusMessage = "Exported sample to \(url.lastPathComponent)"
        } catch {
            statusMessage = "Sample export failed: \(error.localizedDescription)"
        }
    }

    func clearSampleSlot(_ slotId: Int) {
        guard slotId >= 1 && slotId <= TrackerModule.maxSamples else { return }
        pushUndo()
        module.samples[slotId - 1] = Sample(id: slotId)
        engine.syncModule(module)
        statusMessage = String(format: "Cleared Sample Slot %02X", slotId)
    }

    /// Stamp classic ProTracker 9xx Sample Offset breakbeat slices across the current channel.
    func stampBreakbeatSlices(sliceCount: Int, transientBased: Bool, rowStep: Int = 4) {
        guard let smp = module.sample(number: selectedSample), !smp.isEmpty else { return }
        let offsets = SampleDSP.detectSliceOffsets(data: smp.data, sliceCount: sliceCount, transientBased: transientBased)
        pushUndo()
        let period = PeriodTable.period(forNoteIndex: (baseOctave - 1) * 12)
        var stamped = 0
        for (i, byteOffset) in offsets.enumerated() {
            let row = cursorRow + i * max(1, rowStep)
            guard row < 64 else { break }
            let param9xx = UInt8(min(255, byteOffset / 256))
            module.patterns[editingPatternIndex][row, cursorChannel] = PatternCell(
                period: period,
                sample: UInt8(selectedSample),
                effect: param9xx > 0 ? 0x9 : 0x0,
                effectParam: param9xx
            )
            stamped += 1
        }
        engine.syncModule(module)
        statusMessage = "Stamped \(stamped) breakbeat 9xx slices on CH \(cursorChannel + 1)"
    }

    /// Split the selected sample into consecutive sample slots (one slice per slot).
    func splitSampleSlicesToSlots(sliceCount: Int, transientBased: Bool) {
        guard let smp = module.sample(number: selectedSample), !smp.isEmpty else { return }
        let offsets = SampleDSP.detectSliceOffsets(data: smp.data, sliceCount: sliceCount, transientBased: transientBased)
        guard offsets.count > 1 else { return }
        pushUndo()
        let baseName = smp.name.isEmpty ? "Slice" : String(smp.name.prefix(16))
        var created = 0
        for i in 0..<offsets.count {
            let targetSlot = selectedSample + i
            guard targetSlot <= TrackerModule.maxSamples else { break }
            let start = offsets[i]
            let end = (i + 1 < offsets.count) ? offsets[i + 1] : smp.data.count
            guard end > start + 2 else { continue }
            var chunk = Array(smp.data[start..<end])
            if chunk.count % 2 != 0 { chunk.append(0) }
            module.samples[targetSlot - 1] = Sample(
                id: targetSlot,
                name: "\(baseName) #\(i + 1)",
                data: chunk,
                finetune: smp.finetune,
                volume: smp.volume
            )
            created += 1
        }
        engine.syncModule(module)
        statusMessage = "Split into \(created) sample slots (\(String(format: "%02X..%02X", selectedSample, selectedSample + created - 1)))"
    }

    // MARK: - File Operations (.mod)

    func newModule(channels: Int = 4) {
        stop()
        pushUndo()
        module = TrackerModule(title: "Untitled", channelCount: channels)
        currentFileURL = nil
        hasUnsavedChanges = false
        selectedOrderIndex = 0
        editingPatternIndex = 0
        cursorRow = 0
        cursorChannel = 0
        mutedChannels.removeAll()
        soloChannels.removeAll()
        engine.loadModule(module)
        statusMessage = "Created new \(channels)-channel module"
    }

    func loadDemoModule() {
        stop()
        pushUndo()
        module = DemoModuleFactory.makeDemoModule()
        currentFileURL = nil
        hasUnsavedChanges = false
        selectedOrderIndex = 0
        editingPatternIndex = 0
        cursorRow = 0
        cursorChannel = 0
        mutedChannels.removeAll()
        soloChannels.removeAll()
        engine.loadModule(module)
        statusMessage = "Loaded built-in demo: Midnight Paula"
    }

    func openModPanel() {
        let panel = NSOpenPanel()
        panel.title = "Open Tracker Module (.mod, .med, .xm, .s3m)"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "mod") ?? .data,
            UTType(filenameExtension: "med") ?? .data,
            UTType(filenameExtension: "xm") ?? .data,
            UTType(filenameExtension: "s3m") ?? .data,
            .data
        ]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openMod(from: url)
    }

    func openMod(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let decoded = try ModuleLoader.decode(data)
            stop()
            pushUndo()
            self.module = decoded
            self.currentFileURL = url.pathExtension.lowercased() == "mod" ? url : nil
            self.hasUnsavedChanges = false
            self.selectedOrderIndex = 0
            self.editingPatternIndex = decoded.orders.first ?? 0
            self.cursorRow = 0
            self.cursorChannel = 0
            self.mutedChannels.removeAll()
            self.soloChannels.removeAll()
            self.engine.loadModule(decoded)
            self.refreshDuration()
            self.statusMessage = "Opened \"\(decoded.title)\" (\(decoded.formatTag.rawValue), \(decoded.channelCount) CH, \(decoded.patterns.count) patterns)"
        } catch {
            self.statusMessage = "Failed to open module: \(error.localizedDescription)"
        }
    }

    func exportStereoWAVPanel() {
        let panel = NSSavePanel()
        panel.title = "Export Stereo WAV (44.1 kHz, 16-bit PCM)"
        let safeTitle = module.title.isEmpty ? "Untitled" : module.title
        panel.nameFieldStringValue = safeTitle.hasSuffix(".wav") ? safeTitle : "\(safeTitle).wav"
        panel.allowedContentTypes = [.wav]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let snapshot = module
        let sep = stereoSeparation
        let led = ledFilterEnabled
        let interp = linearInterpolation
        statusMessage = "Rendering stereo WAV..."

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                try AudioExporter.exportStereoWAV(
                    module: snapshot,
                    to: url,
                    stereoSeparation: sep,
                    ledFilter: led,
                    linearInterpolation: interp
                )
                DispatchQueue.main.async {
                    self?.statusMessage = "Exported \(url.lastPathComponent)"
                }
            } catch {
                DispatchQueue.main.async {
                    self?.statusMessage = "WAV export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func exportChannelStemsPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose Folder for Per-Channel WAV Stems"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let dirURL = panel.url else { return }

        let snapshot = module
        let sep = stereoSeparation
        let led = ledFilterEnabled
        let interp = linearInterpolation
        statusMessage = "Rendering \(snapshot.channelCount) channel stems..."

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let urls = try AudioExporter.exportChannelStems(
                    module: snapshot,
                    toDirectory: dirURL,
                    stereoSeparation: sep,
                    ledFilter: led,
                    linearInterpolation: interp
                )
                DispatchQueue.main.async {
                    self?.statusMessage = "Exported \(urls.count) channel stems to \(dirURL.lastPathComponent)/"
                }
            } catch {
                DispatchQueue.main.async {
                    self?.statusMessage = "Stem export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func saveMod() {
        if let url = currentFileURL {
            writeMod(to: url)
        } else {
            saveModAsPanel()
        }
    }

    func saveModAsPanel() {
        let panel = NSSavePanel()
        panel.title = "Save Amiga Module (.mod)"
        let safeTitle = module.title.isEmpty ? "Untitled" : module.title
        panel.nameFieldStringValue = safeTitle.hasSuffix(".mod") ? safeTitle : "\(safeTitle).mod"
        panel.allowedContentTypes = [UTType(filenameExtension: "mod") ?? .data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        writeMod(to: url)
    }

    private func writeMod(to url: URL) {
        do {
            let data = ModCodec.encode(module)
            try data.write(to: url)
            currentFileURL = url
            hasUnsavedChanges = false
            statusMessage = "Saved \(url.lastPathComponent) (\(data.count) bytes, \(module.formatTag.rawValue))"
        } catch {
            statusMessage = "Save failed: \(error.localizedDescription)"
        }
    }

    private func sanitizeIndices() {
        selectedOrderIndex = max(0, min(module.orders.count - 1, selectedOrderIndex))
        editingPatternIndex = max(0, min(module.patterns.count - 1, editingPatternIndex))
        cursorChannel = max(0, min(module.channelCount - 1, cursorChannel))
        cursorRow = max(0, min(63, cursorRow))
    }

    // MARK: - Keyboard Event Handling (NoiseTracker / ProTracker layout)

    /// Returns true if the event was handled by the tracker.
    func handleKeyDown(_ event: NSEvent) -> Bool {
        // Don't hijack typing inside TextFields (song title, sample name, search bar),
        // but let Esc or Return cleanly exit the TextField back into tracker keyboard control!
        if let responder = NSApp.keyWindow?.firstResponder, responder is NSTextView {
            if event.keyCode == 53 || event.keyCode == 36 { // Esc or Return
                NSApp.keyWindow?.makeFirstResponder(nil)
                return true
            }
            return false
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let keyCode = event.keyCode
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // Command shortcuts handled by menu or here
        if flags.contains(.command) {
            return false
        }

        // In Toolbar Mode, keep keyboard clean: Space = Play/Stop, Left/Right = Prev/Next, Esc = Expand
        if isToolbarMode {
            switch keyCode {
            case 49: togglePlaySong(); return true
            case 123: playPreviousTrackOrOrder(); return true
            case 124: playNextTrackOrOrder(); return true
            case 53: toggleToolbarMode(); return true
            default: return false
            }
        }

        // In Library Mode, keep keyboard clean: Space = Play/Stop, Left/Right = Prev/Next Track
        if workspaceMode == .library {
            switch keyCode {
            case 49: togglePlaySong(); return true
            case 123: playPreviousLibraryTrack(); return true
            case 124: playNextLibraryTrack(); return true
            default: return false
            }
        }

        // Pane-specific keyboard navigation for Song Order & Samples columns
        switch focusedPane {
        case .samples:
            switch keyCode {
            case 126: // Up -> previous sample
                stopPreview()
                selectedSample = max(1, selectedSample - 1)
                return true
            case 125: // Down -> next sample
                stopPreview()
                selectedSample = min(TrackerModule.maxSamples, selectedSample + 1)
                return true
            case 49: // Space -> play or stop looped sample
                auditionSelectedSample(toggleIfLooped: true)
                return true
            case 53, 123: // Esc or Left -> stop preview & return focus to Pattern Editor
                stopPreview()
                focusedPane = .pattern
                return true
            case 36: // Return -> play or stop looped sample
                auditionSelectedSample(toggleIfLooped: true)
                return true
            default:
                // Allow pitching the highlighted sample with QWERTY piano keys & light up the piano!
                if let semitone = Self.pianoKeyMap[chars] {
                    let noteIndex = max(0, min(35, (baseOctave - 1) * 12 + semitone))
                    playPreview(noteIndex: noteIndex, sampleNumber: selectedSample, toggleIfSameLooped: true)
                    return true
                }
                if chars == "[" { baseOctave = max(1, baseOctave - 1); return true }
                if chars == "]" { baseOctave = min(3, baseOctave + 1); return true }
                return false
            }

        case .orders:
            switch keyCode {
            case 126: // Up -> previous order entry
                selectOrder(max(0, selectedOrderIndex - 1))
                return true
            case 125: // Down -> next order entry
                selectOrder(min(module.orders.count - 1, selectedOrderIndex + 1))
                return true
            case 123: // Left -> decrement pattern number at selected order
                let curPat = module.orders[selectedOrderIndex]
                setOrderPattern(orderIndex: selectedOrderIndex, patternIndex: max(0, curPat - 1))
                return true
            case 124: // Right -> increment pattern number at selected order
                let curPat = module.orders[selectedOrderIndex]
                setOrderPattern(orderIndex: selectedOrderIndex, patternIndex: min(127, curPat + 1))
                return true
            case 49: // Space -> Play / Stop song from selected order
                togglePlaySong()
                return true
            case 36, 53: // Return or Esc -> return focus to Pattern Editor
                focusedPane = .pattern
                return true
            default:
                return false
            }

        case .pattern:
            break
        }

        // Transport & Mode keys (Pattern Editor focused)
        if keyCode == 49 { // Space
            if flags.contains(.shift) {
                playPattern()
            } else {
                togglePlaySong()
            }
            return true
        }
        if keyCode == 53 { // Escape
            toggleEditMode()
            return true
        }
        if keyCode == 36 { // Return
            if isPlaying { stop() } else { playSong() }
            return true
        }

        // Navigation (hold Shift to extend block selection!)
        let extendSel = flags.contains(.shift)
        switch keyCode {
        case 126: // Up
            moveCursor(dRow: flags.contains(.option) ? -16 : -1, extendSelection: extendSel)
            return true
        case 125: // Down
            moveCursor(dRow: flags.contains(.option) ? 16 : 1, extendSelection: extendSel)
            return true
        case 123: // Left
            moveCursor(dCol: -1, extendSelection: extendSel)
            return true
        case 124: // Right
            moveCursor(dCol: 1, extendSelection: extendSel)
            return true
        case 48: // Tab
            jumpChannel(delta: flags.contains(.shift) ? -1 : 1)
            return true
        case 115: // Home
            cursorRow = 0
            return true
        case 119: // End
            cursorRow = 63
            return true
        case 116: // PageUp
            moveCursor(dRow: -16)
            return true
        case 121: // PageDown
            moveCursor(dRow: 16)
            return true
        case 51: // Backspace
            if flags.contains(.shift) {
                deleteRowInChannel()
            } else {
                clearCurrentField(entireCell: false)
            }
            return true
        case 117: // Forward Delete
            clearCurrentField(entireCell: true)
            return true
        case 122: // F1 -> Octave 1
            baseOctave = 1; return true
        case 120: // F2 -> Octave 2
            baseOctave = 2; return true
        case 99: // F3 -> Octave 3
            baseOctave = 3; return true
        default:
            break
        }

        // Octave shift with [ and ]
        if chars == "[" {
            baseOctave = max(1, baseOctave - 1)
            return true
        }
        if chars == "]" {
            baseOctave = min(3, baseOctave + 1)
            return true
        }

        // Sample & Effect hex entry when cursor is in numeric sub-columns
        if cursorSubColumn != .note {
            if let hex = Self.hexValue(for: chars) {
                enterHexDigit(hex)
                return true
            }
            return false
        }

        // NoiseTracker / ProTracker two-octave QWERTY piano keyboard
        if let semitone = Self.pianoKeyMap[chars] {
            enterNote(semitoneOffsetFromBaseOctave: semitone)
            return true
        }

        return false
    }

    private static func hexValue(for char: String) -> UInt8? {
        guard char.count == 1, let scalar = char.unicodeScalars.first else { return nil }
        switch scalar.value {
        case 48...57: return UInt8(scalar.value - 48)       // '0'..'9'
        case 97...102: return UInt8(scalar.value - 97 + 10) // 'a'..'f'
        default: return nil
        }
    }

    /// Classic Amiga NoiseTracker / ProTracker QWERTY piano mapping:
    /// Lower row (Z..M): C..B of `baseOctave`
    /// Upper row (Q..P): C..E of `baseOctave + 1`
    private static let pianoKeyMap: [String: Int] = [
        // Lower octave (0..11)
        "z": 0,  "s": 1,  "x": 2,  "d": 3,  "c": 4,
        "v": 5,  "g": 6,  "b": 7,  "h": 8,  "n": 9,  "j": 10, "m": 11,
        // Upper octave (12..28)
        "q": 12, "2": 13, "w": 14, "3": 15, "e": 16,
        "r": 17, "5": 18, "t": 19, "6": 20, "y": 21, "7": 22, "u": 23,
        "i": 24, "9": 25, "o": 26, "0": 27, "p": 28
    ]
}
