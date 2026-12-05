import SwiftUI
import TrackerCore

private struct CellPickerTarget: Equatable {
    enum Kind: Equatable {
        case note
        case sample
        case effect
    }
    let row: Int
    let channel: Int
    let kind: Kind
}

/// Centerpiece widescreen Pattern Editor with per-channel Paula Oscilloscopes
/// docked 1-to-1 directly above each channel column and crisp vertical dividers.
struct PatternEditorView: View {
    @ObservedObject var vm: TrackerViewModel
    @State private var activePicker: CellPickerTarget?
    @State private var showEchoPopover = false
    @State private var showChordPopover = false

    private let rowColumnWidth: CGFloat = 52
    private let minChannelWidth: CGFloat = 172
    private let rowHeight: CGFloat = 23
    private let scopeHeaderHeight: CGFloat = 86

    var body: some View {
        VStack(spacing: 0) {
            // Pattern & Mixer Toolbar
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Text(String(format: "PATTERN %02X", vm.editingPatternIndex))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.amber)

                    if vm.isEditMode {
                        Text(vm.isPlaying ? "LIVE REC" : "REC")
                            .font(.system(size: 9.5, weight: .black, design: .monospaced))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(StudioTheme.coral)
                            .cornerRadius(3)
                    }
                }

                Divider().frame(height: 14).overlay(StudioTheme.border)

                // Quick Pattern / Track Actions
                HStack(spacing: 4) {
                    PatternToolButton("COPY CH") { vm.copyCurrentChannel() }
                    PatternToolButton("PASTE CH") { vm.pasteIntoCurrentChannel() }
                    PatternToolButton("-1 ST") { vm.transposeChannel(semitones: -1) }
                    PatternToolButton("+1 ST") { vm.transposeChannel(semitones: 1) }
                    PatternToolButton("-OCT") { vm.transposeChannel(semitones: -12) }
                    PatternToolButton("+OCT") { vm.transposeChannel(semitones: 12) }
                    PatternToolButton("CLEAR PAT") { vm.clearCurrentPattern() }

                    Divider().frame(height: 12).overlay(StudioTheme.border)

                    PatternToolButton("INTERP") { vm.interpolateSelection() }
                        .help("Smoothly interpolate effects or notes across Shift-selected rows (Cmd+I)")

                    Button {
                        showEchoPopover = true
                    } label: {
                        Text("ECHO")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.cyan)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(StudioTheme.cyan.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.cyan.opacity(0.35), lineWidth: 1))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("Generate classic Amiga decaying echoes on empty rows")
                    .popover(isPresented: $showEchoPopover, arrowEdge: .bottom) {
                        EchoGeneratorPopover(vm: vm, onDismiss: { showEchoPopover = false })
                    }

                    Button {
                        showChordPopover = true
                    } label: {
                        Text("CHORD")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.amber)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(StudioTheme.amber.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.amber.opacity(0.35), lineWidth: 1))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("Stamp a 0xy chiptune arpeggio or multi-channel chord")
                    .popover(isPresented: $showChordPopover, arrowEdge: .bottom) {
                        ChordHelperPopover(vm: vm, onDismiss: { showChordPopover = false })
                    }

                    Button {
                        activePicker = CellPickerTarget(row: vm.cursorRow, channel: vm.cursorChannel, kind: .effect)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 9))
                            Text("FX PICKER")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        }
                        .foregroundStyle(StudioTheme.emerald)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(StudioTheme.emerald.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.emerald.opacity(0.35), lineWidth: 1))
                        .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("Open interactive Effect Command Picker for current row & channel")
                }

                Spacer(minLength: 8)

                // Stereo Separation & Resampling (moved cleanly here from the old scope strip)
                HStack(spacing: 6) {
                    Text("STEREO")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Slider(value: $vm.stereoSeparation, in: 0...1)
                        .controlSize(.mini)
                        .frame(width: 64)
                        .tint(StudioTheme.cyan)
                    Text("\(Int(vm.stereoSeparation * 100))%")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 30, alignment: .trailing)
                }

                Button {
                    vm.linearInterpolation.toggle()
                } label: {
                    Text(vm.linearInterpolation ? "SMOOTH" : "CRISP")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(StudioTheme.insetBg)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.border, lineWidth: 1))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("Toggle Linear Interpolation (Smooth) vs Nearest-Neighbor Amiga Resampling (Crisp)")

                if !vm.mutedChannels.isEmpty || !vm.soloChannels.isEmpty {
                    Button("UNMUTE ALL") {
                        vm.unmuteAll()
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.amber)
                    .buttonStyle(.plain)
                }

                Divider().frame(height: 14).overlay(StudioTheme.border)

                Button {
                    vm.toggleBarLoop()
                } label: {
                    let isOn = vm.barLoopRange != nil
                    Text(isOn ? "BAR LOOP ON" : "BAR LOOP")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(isOn ? .black : StudioTheme.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(isOn ? StudioTheme.emerald : StudioTheme.insetBg)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(isOn ? StudioTheme.emerald : StudioTheme.border, lineWidth: 1))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("Loop only the current 16-row bar (00–0F, 10–1F, 20–2F, or 30–3F)")

                Toggle(isOn: $vm.followPlayhead) {
                    Text("FOLLOW")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                }
                .toggleStyle(.checkbox)
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(StudioTheme.elevatedBg.opacity(0.65))

            Divider().overlay(StudioTheme.border)

            // Responsive Channel Grid with Docked Per-Channel Paula Scopes
            GeometryReader { geo in
                let availableForChannels = max(0, geo.size.width - rowColumnWidth)
                let computedChannelWidth = max(
                    minChannelWidth,
                    floor(availableForChannels / CGFloat(max(1, vm.module.channelCount)))
                )
                let totalGridWidth = rowColumnWidth + computedChannelWidth * CGFloat(vm.module.channelCount)

                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        // Docked Channel Scope + Header Row (aligned 1-to-1 with pattern columns!)
                        HStack(spacing: 0) {
                            VStack(spacing: 4) {
                                Text("PAULA")
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(StudioTheme.textMuted)
                                Spacer()
                                Text("ROW")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(StudioTheme.textSecondary)
                            }
                            .padding(.vertical, 8)
                            .frame(width: rowColumnWidth, height: scopeHeaderHeight)
                            .background(StudioTheme.panelBg)

                            ForEach(0..<vm.module.channelCount, id: \.self) { ch in
                                let scope = ch < vm.channelScopes.count ? vm.channelScopes[ch] : []
                                let peak = ch < vm.channelPeaks.count ? vm.channelPeaks[ch] : 0
                                let panLabel = (ch % 4 == 0 || ch % 4 == 3) ? "L" : "R"

                                DockedChannelHeader(
                                    channel: ch,
                                    panLabel: panLabel,
                                    samples: scope,
                                    peak: peak,
                                    isCursorChannel: vm.cursorChannel == ch,
                                    isMuted: vm.mutedChannels.contains(ch),
                                    isSolo: vm.soloChannels.contains(ch),
                                    onToggleMute: { vm.toggleMute(channel: ch) },
                                    onToggleSolo: { vm.toggleSolo(channel: ch) },
                                    onSelectChannel: { vm.selectCell(row: vm.cursorRow, channel: ch, subColumn: .note) }
                                )
                                .frame(width: computedChannelWidth, height: scopeHeaderHeight)
                            }
                        }
                        .frame(width: totalGridWidth, alignment: .leading)

                        Divider()
                            .frame(width: totalGridWidth)
                            .overlay(StudioTheme.channelDivider)

                        // 64 Pattern Rows (pinned to identical width & leading alignment as scopes above)
                        ScrollViewReader { proxy in
                            ScrollView(.vertical, showsIndicators: true) {
                                LazyVStack(alignment: .leading, spacing: 0) {
                                    ForEach(0..<64, id: \.self) { row in
                                        PatternRowView(
                                            vm: vm,
                                            row: row,
                                            pattern: vm.currentPattern,
                                            channelCount: vm.module.channelCount,
                                            rowColumnWidth: rowColumnWidth,
                                            channelWidth: computedChannelWidth,
                                            rowHeight: rowHeight,
                                            isPlayhead: vm.isPlaying && vm.playbackPattern == vm.editingPatternIndex && vm.playbackRow == row,
                                            isCursorRow: vm.cursorRow == row,
                                            cursorChannel: vm.cursorChannel,
                                            cursorSubColumn: vm.cursorSubColumn,
                                            isEditMode: vm.isEditMode,
                                            mutedChannels: vm.mutedChannels,
                                            activePicker: activePicker?.row == row ? activePicker : nil,
                                            onSelect: { ch, sub in
                                                vm.focusedPane = .pattern
                                                vm.selectCell(row: row, channel: ch, subColumn: sub)
                                            },
                                            onOpenPicker: { ch, kind in
                                                activePicker = CellPickerTarget(row: row, channel: ch, kind: kind)
                                            },
                                            onClosePicker: {
                                                activePicker = nil
                                            }
                                        )
                                        .frame(width: totalGridWidth, alignment: .leading)
                                        .id(row)
                                    }
                                }
                                .frame(width: totalGridWidth, alignment: .leading)
                                .padding(.vertical, 4)
                            }
                            .frame(width: totalGridWidth, alignment: .leading)
                            .onChange(of: vm.playbackRow) { _, newRow in
                                if vm.isPlaying && vm.followPlayhead {
                                    proxy.scrollTo(newRow, anchor: .center)
                                }
                            }
                            .onChange(of: vm.cursorRow) { _, newRow in
                                if !vm.isPlaying || !vm.followPlayhead {
                                    withAnimation(.linear(duration: 0.06)) {
                                        proxy.scrollTo(newRow, anchor: .center)
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: totalGridWidth, alignment: .leading)
                }
                .background(StudioTheme.insetBg)
            }
        }
        .background(StudioTheme.panelBg)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    vm.isEditMode ? StudioTheme.coral.opacity(0.65) :
                    (vm.focusedPane == .pattern ? StudioTheme.cyan.opacity(0.45) : StudioTheme.border),
                    lineWidth: 1
                )
        )
        .cornerRadius(8)
        .onTapGesture {
            vm.focusPane(.pattern)
        }
    }
}

// MARK: - Docked Channel Header with Live Oscilloscope & VU Meter

private struct DockedChannelHeader: View {
    let channel: Int
    let panLabel: String
    let samples: [Float]
    let peak: Float
    let isCursorChannel: Bool
    let isMuted: Bool
    let isSolo: Bool
    let onToggleMute: () -> Void
    let onToggleSolo: () -> Void
    let onSelectChannel: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            // Top bar: CH number, L/R badge, live LED, Mute / Solo
            HStack(spacing: 5) {
                Circle()
                    .fill(peak > 0.04 && !isMuted ? StudioTheme.emerald : StudioTheme.textMuted.opacity(0.35))
                    .frame(width: 6, height: 6)

                Text(String(format: "CH %02d", channel + 1))
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(isCursorChannel ? StudioTheme.cyan : StudioTheme.textPrimary)

                Text(panLabel)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textMuted)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(StudioTheme.insetBg)
                    .cornerRadius(3)

                Spacer()

                Button(action: onToggleMute) {
                    Text("M")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(isMuted ? .black : StudioTheme.textSecondary)
                        .frame(width: 18, height: 16)
                        .background(isMuted ? StudioTheme.coral : StudioTheme.elevatedBg)
                        .cornerRadius(3)
                }
                .buttonStyle(.plain)

                Button(action: onToggleSolo) {
                    Text("S")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(isSolo ? .black : StudioTheme.textSecondary)
                        .frame(width: 18, height: 16)
                        .background(isSolo ? StudioTheme.violet : StudioTheme.elevatedBg)
                        .cornerRadius(3)
                }
                .buttonStyle(.plain)
            }

            // Live Channel Oscilloscope
            Canvas { context, size in
                let midY = size.height / 2.0

                var base = Path()
                base.move(to: CGPoint(x: 0, y: midY))
                base.addLine(to: CGPoint(x: size.width, y: midY))
                context.stroke(base, with: .color(.white.opacity(0.08)), lineWidth: 1)

                guard samples.count > 1 else { return }
                var path = Path()
                let stepX = size.width / CGFloat(samples.count - 1)
                for (i, s) in samples.enumerated() {
                    let x = CGFloat(i) * stepX
                    let y = midY - CGFloat(max(-1.0, min(1.0, s))) * (size.height * 0.44)
                    if i == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                let waveColor: Color = isMuted ? StudioTheme.textMuted : (isSolo ? StudioTheme.violet : StudioTheme.cyan)
                context.stroke(path, with: .color(waveColor), lineWidth: 1.5)
            }
            .frame(height: 40)
            .background(StudioTheme.insetBg)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.subtleBorder, lineWidth: 1))
            .cornerRadius(4)

            // Peak VU bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.06))
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(isMuted ? StudioTheme.textMuted : StudioTheme.emerald)
                        .frame(width: geo.size.width * CGFloat(min(1.0, max(0.0, peak))))
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(isCursorChannel ? StudioTheme.cyan.opacity(0.07) : StudioTheme.panelBg)
        .overlay(
            Rectangle()
                .frame(width: 1)
                .foregroundStyle(StudioTheme.channelDivider),
            alignment: .leading
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelectChannel()
        }
    }
}

// MARK: - Pattern Row & Cell

private struct PatternRowView: View {
    @ObservedObject var vm: TrackerViewModel
    let row: Int
    let pattern: TrackerCore.Pattern
    let channelCount: Int
    let rowColumnWidth: CGFloat
    let channelWidth: CGFloat
    let rowHeight: CGFloat
    let isPlayhead: Bool
    let isCursorRow: Bool
    let cursorChannel: Int
    let cursorSubColumn: PatternSubColumn
    let isEditMode: Bool
    let mutedChannels: Set<Int>
    let activePicker: CellPickerTarget?
    let onSelect: (Int, PatternSubColumn) -> Void
    let onOpenPicker: (Int, CellPickerTarget.Kind) -> Void
    let onClosePicker: () -> Void

    private var rowBackground: Color {
        if isPlayhead { return StudioTheme.playheadRowBg }
        if isCursorRow { return StudioTheme.cursorRowBg }
        if row % 16 == 0 { return StudioTheme.rowBarBg }
        if row % 4 == 0 { return StudioTheme.rowBeatBg }
        return Color.clear
    }

    var body: some View {
        HStack(spacing: 0) {
            // Hex row index (00..3F) — click to scrub playhead directly to this row!
            let inBarLoop = vm.barLoopRange?.contains(row) == true
            ZStack(alignment: .leading) {
                if inBarLoop {
                    Rectangle()
                        .fill(StudioTheme.emerald)
                        .frame(width: 3)
                }
                Text(String(format: "%02X", row))
                    .font(StudioTheme.gridRowNumFont)
                    .foregroundStyle(
                        isPlayhead ? StudioTheme.cyan :
                        (inBarLoop ? StudioTheme.emerald :
                         (row % 16 == 0 ? StudioTheme.amber :
                          (row % 4 == 0 ? StudioTheme.textSecondary : StudioTheme.textMuted)))
                    )
                    .frame(maxWidth: .infinity)
            }
            .frame(width: rowColumnWidth, height: rowHeight)
            .contentShape(Rectangle())
            .onTapGesture {
                vm.focusPane(.pattern)
                vm.scrubToRow(row)
            }
            .help("Click row \(String(format: "%02X", row)) to jump playhead here")

            ForEach(0..<channelCount, id: \.self) { ch in
                let cell = pattern[row, ch]
                let isSelectedCell = isCursorRow && cursorChannel == ch
                let isMuted = mutedChannels.contains(ch)
                let cellPickerKind: CellPickerTarget.Kind? = (activePicker?.channel == ch) ? activePicker?.kind : nil

                PatternCellView(
                    vm: vm,
                    row: row,
                    channel: ch,
                    cell: cell,
                    isSelectedCell: isSelectedCell,
                    activeSubColumn: isSelectedCell ? cursorSubColumn : nil,
                    isEditMode: isEditMode,
                    isMuted: isMuted,
                    openPickerKind: cellPickerKind,
                    onSelectSubColumn: { sub in
                        onSelect(ch, sub)
                    },
                    onOpenPicker: { kind in
                        onOpenPicker(ch, kind)
                    },
                    onClosePicker: onClosePicker
                )
                .frame(width: channelWidth, height: rowHeight)
                .background(
                    vm.isCellInSelection(row: row, channel: ch)
                        ? StudioTheme.cyan.opacity(0.16)
                        : (ch % 2 == 1 ? StudioTheme.channelAltBg : Color.clear)
                )
                .overlay(
                    Rectangle()
                        .frame(width: 1)
                        .foregroundStyle(StudioTheme.channelDivider),
                    alignment: .leading
                )
            }
        }
        .background(rowBackground)
    }
}

private struct PatternCellView: View {
    @ObservedObject var vm: TrackerViewModel
    let row: Int
    let channel: Int
    let cell: PatternCell
    let isSelectedCell: Bool
    let activeSubColumn: PatternSubColumn?
    let isEditMode: Bool
    let isMuted: Bool
    let openPickerKind: CellPickerTarget.Kind?
    let onSelectSubColumn: (PatternSubColumn) -> Void
    let onOpenPicker: (CellPickerTarget.Kind) -> Void
    let onClosePicker: () -> Void

    var body: some View {
        let noteStr = cell.noteString
        let smpStr = cell.sampleString
        let fxStr = cell.effectString
        let smpChars = Array(smpStr)
        let fxChars = Array(fxStr)
        let cursorBg = isEditMode ? StudioTheme.editCursorBg : StudioTheme.navCursorBg

        HStack(spacing: 10) {
            // Note (3 chars, e.g. C-2 or ---) — click to open 3-octave Note Piano
            Text(noteStr)
                .foregroundStyle(cell.period > 0 ? StudioTheme.textPrimary : StudioTheme.textMuted)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(activeSubColumn == .note ? cursorBg : Color.clear)
                .cornerRadius(3)
                .onTapGesture {
                    onSelectSubColumn(.note)
                    onOpenPicker(.note)
                }
                .help(cell.period > 0 ? "\(noteStr) (period \(cell.period)) — click to pick note" : "Click to pick a note on the piano")
                .popover(
                    isPresented: Binding(
                        get: { openPickerKind == .note },
                        set: { open in if !open { onClosePicker() } }
                    ),
                    arrowEdge: .bottom
                ) {
                    NotePianoPopover(vm: vm, row: row, channel: channel, onDismiss: onClosePicker)
                }

            // Sample (2 hex digits, e.g. 01 or --) — click to open Sample Picker
            HStack(spacing: 1) {
                Text(String(smpChars[0]))
                    .padding(.horizontal, 1.5)
                    .background(activeSubColumn == .sampleHigh ? cursorBg : Color.clear)
                    .cornerRadius(2)
                    .onTapGesture {
                        onSelectSubColumn(.sampleHigh)
                        onOpenPicker(.sample)
                    }
                Text(String(smpChars[1]))
                    .padding(.horizontal, 1.5)
                    .background(activeSubColumn == .sampleLow ? cursorBg : Color.clear)
                    .cornerRadius(2)
                    .onTapGesture {
                        onSelectSubColumn(.sampleLow)
                        onOpenPicker(.sample)
                    }
            }
            .foregroundStyle(cell.sample > 0 ? StudioTheme.amber : StudioTheme.textMuted)
            .help(cell.sample > 0 ? "Sample #\(smpStr): \(vm.module.sample(number: Int(cell.sample))?.name ?? "") — click to change" : "Click to pick a sample")
            .popover(
                isPresented: Binding(
                    get: { openPickerKind == .sample },
                    set: { open in if !open { onClosePicker() } }
                ),
                arrowEdge: .bottom
            ) {
                SamplePickerPopover(vm: vm, row: row, channel: channel, onDismiss: onClosePicker)
            }

            // Effect (3 hex digits, e.g. C40 or ---) — visual volume sparkbar + hover tooltip + Effect Picker
            HStack(spacing: 1) {
                Text(String(fxChars[0]))
                    .padding(.horizontal, 1.5)
                    .background(activeSubColumn == .effectCmd ? cursorBg : Color.clear)
                    .cornerRadius(2)
                    .onTapGesture {
                        onSelectSubColumn(.effectCmd)
                        onOpenPicker(.effect)
                    }
                Text(String(fxChars[1]))
                    .padding(.horizontal, 1.5)
                    .background(activeSubColumn == .effectHigh ? cursorBg : Color.clear)
                    .cornerRadius(2)
                    .onTapGesture {
                        onSelectSubColumn(.effectHigh)
                        onOpenPicker(.effect)
                    }
                Text(String(fxChars[2]))
                    .padding(.horizontal, 1.5)
                    .background(activeSubColumn == .effectLow ? cursorBg : Color.clear)
                    .cornerRadius(2)
                    .onTapGesture {
                        onSelectSubColumn(.effectLow)
                        onOpenPicker(.effect)
                    }
            }
            .background(alignment: .bottomLeading) {
                // Visual Volume Sparkbar for Cxx Set Volume commands
                if cell.effect == 0xC {
                    let ratio = CGFloat(min(64, Int(cell.effectParam))) / 64.0
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(StudioTheme.emerald.opacity(0.24))
                            .frame(width: geo.size.width * ratio, height: 3)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
            .foregroundStyle(
                (cell.effect == 0 && cell.effectParam == 0)
                    ? StudioTheme.textMuted
                    : (cell.effect == 0xE ? StudioTheme.violet : StudioTheme.emerald)
            )
            .help(
                (cell.effect == 0 && cell.effectParam == 0)
                    ? "Click to pick a ProTracker effect command"
                    : "\(EffectReference.describe(effect: cell.effect, param: cell.effectParam)) — click to edit"
            )
            .popover(
                isPresented: Binding(
                    get: { openPickerKind == .effect },
                    set: { open in if !open { onClosePicker() } }
                ),
                arrowEdge: .trailing
            ) {
                EffectPickerPopover(
                    vm: vm,
                    row: row,
                    channel: channel,
                    onDismiss: onClosePicker
                )
            }
        }
        .font(StudioTheme.gridFont)
        .opacity(isMuted ? 0.35 : 1.0)
    }
}

private struct PatternToolButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(StudioTheme.insetBg)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }
}
