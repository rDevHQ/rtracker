import SwiftUI
import TrackerCore

/// Catalog entry for the interactive ProTracker / NoiseTracker Effect Command Picker.
struct EffectSpec: Identifiable, Hashable {
    enum Category: String, CaseIterable {
        case pitch = "Pitch & Modulation"
        case volume = "Volume & Expression"
        case timing = "Sample, Timing & Hardware"
        case flow = "Song Flow & Tempo"
    }

    enum ParamMode: Hashable {
        case singleByte(label: String, min: Int, max: Int, unit: String)
        case dualNibble(xLabel: String, yLabel: String)
        case extendedNibble(subCmd: UInt8, label: String, min: Int, max: Int)
        case bcdRow
        case ledFilter
    }

    let id: String
    let code: String
    let name: String
    let summary: String
    let category: Category
    let effect: UInt8
    let defaultParam: UInt8
    let paramMode: ParamMode
    let presets: [(label: String, param: UInt8)]

    static func == (lhs: EffectSpec, rhs: EffectSpec) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    var isExtended: Bool { effect == 0xE }

    func matches(effect: UInt8, param: UInt8) -> Bool {
        if effect == 0 && param == 0 { return false }
        if self.effect != (effect & 0x0F) { return false }
        if case .extendedNibble(let subCmd, _, _, _) = paramMode {
            return (param >> 4) == subCmd
        }
        if case .ledFilter = paramMode {
            return (param >> 4) == 0x0
        }
        return true
    }

    static let catalog: [EffectSpec] = [
        // Pitch & Modulation
        EffectSpec(
            id: "0xy", code: "0xy", name: "Arpeggio",
            summary: "Cycles base note, +x semitones, +y semitones every tick",
            category: .pitch, effect: 0x0, defaultParam: 0x37,
            paramMode: .dualNibble(xLabel: "Note 2 (+x st)", yLabel: "Note 3 (+y st)"),
            presets: [("Minor (37)", 0x37), ("Major (47)", 0x47), ("Oct (0C)", 0x0C), ("Sus4 (57)", 0x57), ("Min7 (3A)", 0x3A)]
        ),
        EffectSpec(
            id: "1xx", code: "1xx", name: "Slide Up",
            summary: "Portamento pitch smoothly up by xx per tick",
            category: .pitch, effect: 0x1, defaultParam: 0x04,
            paramMode: .singleByte(label: "Slide Speed", min: 1, max: 64, unit: ""),
            presets: [("Slow (02)", 0x02), ("Med (06)", 0x06), ("Fast (10)", 0x10)]
        ),
        EffectSpec(
            id: "2xx", code: "2xx", name: "Slide Down",
            summary: "Portamento pitch smoothly down by xx per tick",
            category: .pitch, effect: 0x2, defaultParam: 0x04,
            paramMode: .singleByte(label: "Slide Speed", min: 1, max: 64, unit: ""),
            presets: [("Slow (02)", 0x02), ("Med (06)", 0x06), ("Fast (10)", 0x10)]
        ),
        EffectSpec(
            id: "3xx", code: "3xx", name: "Tone Portamento",
            summary: "Glide smoothly toward the note on this row at speed xx",
            category: .pitch, effect: 0x3, defaultParam: 0x08,
            paramMode: .singleByte(label: "Glide Speed", min: 0, max: 64, unit: ""),
            presets: [("Continue (00)", 0x00), ("Smooth (06)", 0x06), ("Quick (14)", 0x14)]
        ),
        EffectSpec(
            id: "4xy", code: "4xy", name: "Vibrato",
            summary: "Modulate pitch up/down with speed x and depth y",
            category: .pitch, effect: 0x4, defaultParam: 0x42,
            paramMode: .dualNibble(xLabel: "Speed (x)", yLabel: "Depth (y)"),
            presets: [("Subtle (42)", 0x42), ("Classic (44)", 0x44), ("Wide (68)", 0x68), ("Continue (00)", 0x00)]
        ),
        EffectSpec(
            id: "E1x", code: "E1x", name: "Fine Slide Up",
            summary: "Nudge pitch slightly higher once on this row",
            category: .pitch, effect: 0xE, defaultParam: 0x12,
            paramMode: .extendedNibble(subCmd: 0x1, label: "Fine Amount", min: 1, max: 15),
            presets: []
        ),
        EffectSpec(
            id: "E2x", code: "E2x", name: "Fine Slide Down",
            summary: "Nudge pitch slightly lower once on this row",
            category: .pitch, effect: 0xE, defaultParam: 0x22,
            paramMode: .extendedNibble(subCmd: 0x2, label: "Fine Amount", min: 1, max: 15),
            presets: []
        ),

        // Volume & Expression
        EffectSpec(
            id: "Cxx", code: "Cxx", name: "Set Volume",
            summary: "Set channel volume immediately (00 = silent, 40 = max 64)",
            category: .volume, effect: 0xC, defaultParam: 0x30,
            paramMode: .singleByte(label: "Volume", min: 0, max: 64, unit: "/ 64"),
            presets: [("Mute (00)", 0x00), ("Soft (18)", 0x18), ("Med (28)", 0x28), ("Full (40)", 0x40)]
        ),
        EffectSpec(
            id: "Axy", code: "Axy", name: "Volume Slide",
            summary: "Fade volume up (+x) or down (-y) every tick",
            category: .volume, effect: 0xA, defaultParam: 0x04,
            paramMode: .dualNibble(xLabel: "Fade Up (+x)", yLabel: "Fade Down (-y)"),
            presets: [("Fade Out (02)", 0x02), ("Quick Out (06)", 0x06), ("Fade In (20)", 0x20)]
        ),
        EffectSpec(
            id: "5xy", code: "5xy", name: "Porta + Vol Slide",
            summary: "Continue Tone Portamento while sliding volume (+x / -y)",
            category: .volume, effect: 0x5, defaultParam: 0x02,
            paramMode: .dualNibble(xLabel: "Vol Up (+x)", yLabel: "Vol Down (-y)"),
            presets: []
        ),
        EffectSpec(
            id: "6xy", code: "6xy", name: "Vibrato + Vol Slide",
            summary: "Continue Vibrato while sliding volume (+x / -y)",
            category: .volume, effect: 0x6, defaultParam: 0x02,
            paramMode: .dualNibble(xLabel: "Vol Up (+x)", yLabel: "Vol Down (-y)"),
            presets: []
        ),
        EffectSpec(
            id: "7xy", code: "7xy", name: "Tremolo",
            summary: "Modulate volume up/down with speed x and depth y",
            category: .volume, effect: 0x7, defaultParam: 0x44,
            paramMode: .dualNibble(xLabel: "Speed (x)", yLabel: "Depth (y)"),
            presets: [("Gentle (33)", 0x33), ("Pulse (66)", 0x66)]
        ),
        EffectSpec(
            id: "EAx", code: "EAx", name: "Fine Vol Up",
            summary: "Increase volume by x once on this row",
            category: .volume, effect: 0xE, defaultParam: 0xA4,
            paramMode: .extendedNibble(subCmd: 0xA, label: "Amount (+x)", min: 1, max: 15),
            presets: []
        ),
        EffectSpec(
            id: "EBx", code: "EBx", name: "Fine Vol Down",
            summary: "Decrease volume by x once on this row",
            category: .volume, effect: 0xE, defaultParam: 0xB4,
            paramMode: .extendedNibble(subCmd: 0xB, label: "Amount (-x)", min: 1, max: 15),
            presets: []
        ),

        // Sample, Timing & Hardware
        EffectSpec(
            id: "9xx", code: "9xx", name: "Sample Offset",
            summary: "Start playback at byte offset xx × 256 (great for drum breaks)",
            category: .timing, effect: 0x9, defaultParam: 0x08,
            paramMode: .singleByte(label: "Offset (×256 B)", min: 1, max: 255, unit: ""),
            presets: [("04", 0x04), ("08", 0x08), ("10", 0x10), ("20", 0x20)]
        ),
        EffectSpec(
            id: "8xx", code: "8xx", name: "Set Panning",
            summary: "Position channel in stereo field (00 Left · 80 Center · FF Right)",
            category: .timing, effect: 0x8, defaultParam: 0x80,
            paramMode: .singleByte(label: "Pan Position", min: 0, max: 255, unit: ""),
            presets: [("Left (00)", 0x00), ("Center (80)", 0x80), ("Right (FF)", 0xFF)]
        ),
        EffectSpec(
            id: "E9x", code: "E9x", name: "Retrigger Note",
            summary: "Re-trigger the note every x ticks (snare rolls / stutter)",
            category: .timing, effect: 0xE, defaultParam: 0x93,
            paramMode: .extendedNibble(subCmd: 0x9, label: "Every x ticks", min: 1, max: 15),
            presets: [("2 ticks", 0x92), ("3 ticks", 0x93)]
        ),
        EffectSpec(
            id: "ECx", code: "ECx", name: "Note Cut",
            summary: "Cut note volume to 0 after x ticks (staccato / tight hats)",
            category: .timing, effect: 0xE, defaultParam: 0xC3,
            paramMode: .extendedNibble(subCmd: 0xC, label: "Cut at tick", min: 0, max: 15),
            presets: [("Tick 2", 0xC2), ("Tick 3", 0xC3), ("Tick 4", 0xC4)]
        ),
        EffectSpec(
            id: "EDx", code: "EDx", name: "Note Delay",
            summary: "Delay triggering the note by x ticks (swing / groove)",
            category: .timing, effect: 0xE, defaultParam: 0xD3,
            paramMode: .extendedNibble(subCmd: 0xD, label: "Delay ticks", min: 1, max: 15),
            presets: [("1 tick", 0xD1), ("2 ticks", 0xD2), ("3 ticks", 0xD3)]
        ),
        EffectSpec(
            id: "E0x", code: "E0x", name: "Amiga LED Filter",
            summary: "Toggle the hardware A500 low-pass filter (E00 Off / E01 On)",
            category: .timing, effect: 0xE, defaultParam: 0x01,
            paramMode: .ledFilter,
            presets: [("Filter OFF (E00)", 0x00), ("Filter ON (E01)", 0x01)]
        ),

        // Song Flow & Tempo
        EffectSpec(
            id: "Fxx", code: "Fxx", name: "Set Speed / BPM",
            summary: "01–1F sets ticks/row (Speed); 20–FF sets Tempo in BPM",
            category: .flow, effect: 0xF, defaultParam: 0x06,
            paramMode: .singleByte(label: "Speed / BPM", min: 1, max: 255, unit: ""),
            presets: [("Spd 3", 0x03), ("Spd 6", 0x06), ("125 BPM", 125), ("140 BPM", 140)]
        ),
        EffectSpec(
            id: "Dxx", code: "Dxx", name: "Pattern Break",
            summary: "End pattern early and jump to next order at row xx (BCD)",
            category: .flow, effect: 0xD, defaultParam: 0x00,
            paramMode: .bcdRow,
            presets: [("Row 00", 0x00), ("Row 16", 0x16), ("Row 32", 0x32)]
        ),
        EffectSpec(
            id: "Bxx", code: "Bxx", name: "Position Jump",
            summary: "Jump playback to song order index xx",
            category: .flow, effect: 0xB, defaultParam: 0x00,
            paramMode: .singleByte(label: "Target Order", min: 0, max: 127, unit: ""),
            presets: [("Order 00", 0x00)]
        ),
        EffectSpec(
            id: "E6x", code: "E6x", name: "Pattern Loop",
            summary: "E60 marks loop start; E6x repeats from start x times",
            category: .flow, effect: 0xE, defaultParam: 0x60,
            paramMode: .extendedNibble(subCmd: 0x6, label: "Loop Count (0=Start)", min: 0, max: 15),
            presets: [("Mark Start", 0x60), ("Loop 2x", 0x62), ("Loop 4x", 0x64)]
        ),
        EffectSpec(
            id: "EEx", code: "EEx", name: "Pattern Delay",
            summary: "Repeat the current row x extra times",
            category: .flow, effect: 0xE, defaultParam: 0xE1,
            paramMode: .extendedNibble(subCmd: 0xE, label: "Extra Rows", min: 1, max: 15),
            presets: []
        )
    ]

    static func spec(for effect: UInt8, param: UInt8) -> EffectSpec? {
        catalog.first { $0.matches(effect: effect, param: param) }
    }
}

/// Interactive popover shown when clicking an effect column cell on any pattern row.
struct EffectPickerPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let row: Int
    let channel: Int
    let onDismiss: () -> Void

    @State private var searchText: String = ""

    private var cell: PatternCell {
        vm.currentPattern[row, channel]
    }

    private var activeSpec: EffectSpec? {
        EffectSpec.spec(for: cell.effect, param: cell.effectParam)
    }

    private var filteredCatalog: [EffectSpec] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return EffectSpec.catalog }
        return EffectSpec.catalog.filter {
            $0.code.lowercased().contains(q) ||
            $0.name.lowercased().contains(q) ||
            $0.summary.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header with live cell badge & Clear button
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "EFFECT · ROW %02X · CH %02d", row, channel + 1))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    HStack(spacing: 6) {
                        Text(cell.effectString)
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(
                                (cell.effect == 0 && cell.effectParam == 0)
                                    ? StudioTheme.textMuted
                                    : (cell.effect == 0xE ? StudioTheme.violet : StudioTheme.emerald)
                            )
                        Text(EffectReference.describe(effect: cell.effect, param: cell.effectParam))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(StudioTheme.textPrimary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if !(cell.effect == 0 && cell.effectParam == 0) {
                    Button {
                        vm.setCellEffect(row: row, channel: channel, effect: 0, param: 0)
                    } label: {
                        Text("CLEAR")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.coral)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(StudioTheme.coral.opacity(0.14))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 22, height: 22)
                        .background(StudioTheme.elevatedBg)
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(StudioTheme.elevatedBg.opacity(0.75))

            Divider().overlay(StudioTheme.border)

            // Active Effect Parameter Editor (when an effect is selected)
            if let spec = activeSpec {
                EffectParameterControls(
                    spec: spec,
                    currentParam: cell.effectParam,
                    onChange: { newParam in
                        vm.setCellEffect(row: row, channel: channel, effect: spec.effect, param: newParam, recordUndo: false)
                    }
                )
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(StudioTheme.panelBg)

                Divider().overlay(StudioTheme.border)
            }

            // Quick Filter Bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(StudioTheme.textMuted)
                TextField("Filter effects (e.g. vibrato, arp, Cxx, cut)...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(StudioTheme.textPrimary)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(StudioTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(StudioTheme.insetBg)

            Divider().overlay(StudioTheme.subtleBorder)

            // Categorized Effect Reference & Selector List
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(EffectSpec.Category.allCases, id: \.self) { category in
                        let items = filteredCatalog.filter { $0.category == category }
                        if !items.isEmpty {
                            Text(category.rawValue.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(StudioTheme.textMuted)
                                .padding(.horizontal, 10)
                                .padding(.top, 8)
                                .padding(.bottom, 3)

                            ForEach(items) { spec in
                                let isSelected = activeSpec?.id == spec.id
                                Button {
                                    vm.setCellEffect(row: row, channel: channel, effect: spec.effect, param: spec.defaultParam)
                                } label: {
                                    HStack(spacing: 10) {
                                        Text(spec.code)
                                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(spec.isExtended ? StudioTheme.violet : StudioTheme.emerald)
                                            .frame(width: 34, alignment: .leading)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background((spec.isExtended ? StudioTheme.violet : StudioTheme.emerald).opacity(0.12))
                                            .cornerRadius(4)

                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(spec.name)
                                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(StudioTheme.textPrimary)
                                            Text(spec.summary)
                                                .font(.system(size: 10, design: .default))
                                                .foregroundStyle(StudioTheme.textSecondary)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 4)

                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(StudioTheme.cyan)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(isSelected ? StudioTheme.cyan.opacity(0.13) : Color.clear)
                                    .cornerRadius(5)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 8)
            }
            .background(StudioTheme.insetBg)
        }
        .frame(width: 410, height: 470)
        .background(StudioTheme.panelBg)
    }
}

private struct EffectParameterControls: View {
    let spec: EffectSpec
    let currentParam: UInt8
    let onChange: (UInt8) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch spec.paramMode {
            case .singleByte(let label, let minVal, let maxVal, let unit):
                let clamped = max(minVal, min(maxVal, Int(currentParam)))
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(label.uppercased())
                            .foregroundStyle(StudioTheme.textSecondary)
                        Spacer()
                        Text("\(clamped)\(unit.isEmpty ? "" : " \(unit)")  (0x\(String(format: "%02X", currentParam)))")
                            .foregroundStyle(StudioTheme.cyan)
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    Slider(
                        value: Binding(
                            get: { Double(clamped) },
                            set: { onChange(UInt8($0)) }
                        ),
                        in: Double(minVal)...Double(maxVal),
                        step: 1
                    )
                    .controlSize(.mini)
                    .tint(StudioTheme.emerald)
                }

            case .dualNibble(let xLabel, let yLabel):
                let x = Int((currentParam >> 4) & 0x0F)
                let y = Int(currentParam & 0x0F)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(xLabel.uppercased()).foregroundStyle(StudioTheme.textSecondary)
                            Spacer()
                            Text(String(format: "%X (%d)", x, x)).foregroundStyle(StudioTheme.cyan)
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(x) },
                                set: { onChange((UInt8($0) << 4) | (currentParam & 0x0F)) }
                            ),
                            in: 0...15,
                            step: 1
                        )
                        .controlSize(.mini)
                        .tint(StudioTheme.emerald)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(yLabel.uppercased()).foregroundStyle(StudioTheme.textSecondary)
                            Spacer()
                            Text(String(format: "%X (%d)", y, y)).foregroundStyle(StudioTheme.cyan)
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        Slider(
                            value: Binding(
                                get: { Double(y) },
                                set: { onChange((currentParam & 0xF0) | UInt8($0)) }
                            ),
                            in: 0...15,
                            step: 1
                        )
                        .controlSize(.mini)
                        .tint(StudioTheme.emerald)
                    }
                }

            case .extendedNibble(let subCmd, let label, let minVal, let maxVal):
                let y = max(minVal, min(maxVal, Int(currentParam & 0x0F)))
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(label.uppercased()).foregroundStyle(StudioTheme.textSecondary)
                        Spacer()
                        Text("\(y)  (E\(String(format: "%X%X", subCmd, y)))").foregroundStyle(StudioTheme.violet)
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    Slider(
                        value: Binding(
                            get: { Double(y) },
                            set: { onChange((subCmd << 4) | (UInt8($0) & 0x0F)) }
                        ),
                        in: Double(minVal)...Double(maxVal),
                        step: 1
                    )
                    .controlSize(.mini)
                    .tint(StudioTheme.violet)
                }

            case .bcdRow:
                let decRow = min(63, Int((currentParam >> 4) & 0x0F) * 10 + Int(currentParam & 0x0F))
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("TARGET ROW (BCD)").foregroundStyle(StudioTheme.textSecondary)
                        Spacer()
                        Text(String(format: "Row %02d (D%02d)", decRow, decRow)).foregroundStyle(StudioTheme.cyan)
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    Slider(
                        value: Binding(
                            get: { Double(decRow) },
                            set: { val in
                                let r = Int(val)
                                let bcd = UInt8(((r / 10) << 4) | (r % 10))
                                onChange(bcd)
                            }
                        ),
                        in: 0...63,
                        step: 1
                    )
                    .controlSize(.mini)
                    .tint(StudioTheme.emerald)
                }

            case .ledFilter:
                let isOn = (currentParam & 0x0F) != 0
                HStack {
                    Text("AMIGA A500 LED FILTER")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { isOn },
                        set: { onChange($0 ? 0x01 : 0x00) }
                    )) {
                        Text("OFF (E00)").tag(false)
                        Text("ON (E01)").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 170)
                }
            }

            // Quick Presets Row
            if !spec.presets.isEmpty {
                HStack(spacing: 5) {
                    Text("PRESETS")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textMuted)
                    ForEach(spec.presets, id: \.label) { preset in
                        Button(preset.label) {
                            onChange(preset.param)
                        }
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(currentParam == preset.param ? .black : StudioTheme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(currentParam == preset.param ? StudioTheme.cyan : StudioTheme.elevatedBg)
                        .cornerRadius(4)
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
