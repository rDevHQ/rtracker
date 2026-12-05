import SwiftUI
import TrackerCore

/// Inline Sample Picker popover when clicking a row's Sample column (`01` / `--`).
struct SamplePickerPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let row: Int
    let channel: Int
    let onDismiss: () -> Void

    @State private var showEmptySlots = false

    private var cell: PatternCell {
        vm.currentPattern[row, channel]
    }

    private var displayedSamples: [Sample] {
        if showEmptySlots {
            return vm.module.samples
        }
        let nonEmpty = vm.module.samples.filter { !$0.isEmpty }
        return nonEmpty.isEmpty ? vm.module.samples : nonEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(String(format: "SAMPLE · ROW %02X · CH %02d", row, channel + 1))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Text(cell.sample > 0 ? String(format: "#%02X · %@", cell.sample, vm.module.sample(number: Int(cell.sample))?.name ?? "") : "None (--)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(cell.sample > 0 ? StudioTheme.amber : StudioTheme.textMuted)
                        .lineLimit(1)
                }

                Spacer()

                if cell.sample > 0 {
                    Button {
                        vm.setCellSample(row: row, channel: channel, sampleNumber: 0)
                        onDismiss()
                    } label: {
                        Text("CLEAR")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.coral)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3.5)
                            .background(StudioTheme.coral.opacity(0.14))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }

                Toggle("All 31", isOn: $showEmptySlots)
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(StudioTheme.elevatedBg.opacity(0.75))

            Divider().overlay(StudioTheme.border)

            // Sample List with Mini Waveforms & Live Audition
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(displayedSamples) { sample in
                        let isSelected = Int(cell.sample) == sample.id
                        HStack(spacing: 8) {
                            Text(String(format: "%02X", sample.id))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(isSelected ? StudioTheme.amber : StudioTheme.textSecondary)
                                .frame(width: 22, alignment: .leading)

                            MiniSampleWave(sample: sample)
                                .frame(width: 44, height: 18)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(sample.name.isEmpty ? (sample.isEmpty ? "Empty Slot" : "Sample \(sample.id)") : sample.name)
                                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular, design: .monospaced))
                                    .foregroundStyle(sample.isEmpty ? StudioTheme.textMuted : StudioTheme.textPrimary)
                                    .lineLimit(1)
                                if !sample.isEmpty {
                                    Text("\(sample.data.count) B · Vol \(sample.volume)\(sample.isLooped ? " · Loop" : "")")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(StudioTheme.textMuted)
                                }
                            }

                            Spacer(minLength: 4)

                            if !sample.isEmpty {
                                Button {
                                    let period = cell.period > 0 ? cell.period : PeriodTable.period(forNoteIndex: (vm.baseOctave - 1) * 12)
                                    vm.engine.triggerPreviewNote(period: period, sampleNumber: sample.id)
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(StudioTheme.cyan)
                                        .frame(width: 22, height: 20)
                                        .background(StudioTheme.elevatedBg)
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)
                                .help("Audition sample")
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(isSelected ? StudioTheme.amber.opacity(0.16) : Color.clear)
                        .cornerRadius(5)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            vm.setCellSample(row: row, channel: channel, sampleNumber: UInt8(sample.id))
                            onDismiss()
                        }
                    }
                }
                .padding(6)
            }
            .background(StudioTheme.insetBg)
        }
        .frame(width: 340, height: 340)
        .background(StudioTheme.panelBg)
    }
}

private struct MiniSampleWave: View {
    let sample: Sample

    var body: some View {
        Canvas { context, size in
            let midY = size.height / 2
            guard !sample.data.isEmpty else { return }
            let bins = max(1, Int(size.width))
            let total = sample.data.count
            var path = Path()
            for px in 0..<bins {
                let sIdx = px * total / bins
                let eIdx = min(total, (px + 1) * total / bins)
                var maxAbs: Int = 0
                for i in sIdx..<max(sIdx + 1, eIdx) {
                    let a = abs(Int(sample.data[i]))
                    if a > maxAbs { maxAbs = a }
                }
                let h = (CGFloat(maxAbs) / 128.0) * (size.height * 0.45)
                let x = CGFloat(px)
                path.move(to: CGPoint(x: x, y: midY - max(0.5, h)))
                path.addLine(to: CGPoint(x: x, y: midY + max(0.5, h)))
            }
            context.stroke(path, with: .color(StudioTheme.amber.opacity(0.85)), lineWidth: 1)
        }
        .background(StudioTheme.panelBg)
        .cornerRadius(3)
    }
}

/// Inline 3-Octave Piano Keyboard popover when clicking a row's Note column (`C-2` / `---`).
struct NotePianoPopover: View {
    @ObservedObject var vm: TrackerViewModel
    let row: Int
    let channel: Int
    let onDismiss: () -> Void

    private var cell: PatternCell {
        vm.currentPattern[row, channel]
    }

    private var activeNoteIndex: Int? {
        guard cell.period > 0 else { return nil }
        return PeriodTable.nearestNoteIndex(forPeriod: cell.period)
    }

    // White key semitones in an octave: C, D, E, F, G, A, B
    private let whiteSemitones = [0, 2, 4, 5, 7, 9, 11]
    // Black key semitones mapped to white-key gap index (0..6): C#(0), D#(1), F#(3), G#(4), A#(5)
    private let blackKeys: [(semitone: Int, afterWhiteIdx: Int)] = [
        (1, 0), (3, 1), (6, 3), (8, 4), (10, 5)
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(String(format: "NOTE · ROW %02X · CH %02d", row, channel + 1))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Text(cell.period > 0 ? "\(cell.noteString)  (period \(cell.period))" : "No Note (---)")
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(cell.period > 0 ? StudioTheme.cyan : StudioTheme.textMuted)
                }

                Spacer()

                if cell.period > 0 {
                    Button {
                        vm.setCellNote(row: row, channel: channel, period: 0)
                        onDismiss()
                    } label: {
                        Text("CLEAR")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.coral)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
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
            .padding(.vertical, 8)
            .background(StudioTheme.elevatedBg.opacity(0.75))

            Divider().overlay(StudioTheme.border)

            // 3 Octaves (C-1 .. B-3)
            VStack(spacing: 8) {
                ForEach(1...3, id: \.self) { octave in
                    octaveRow(octave: octave)
                }
            }
            .padding(10)
            .background(StudioTheme.insetBg)
        }
        .frame(width: 316)
        .background(StudioTheme.panelBg)
    }

    private func octaveRow(octave: Int) -> some View {
        let baseIdx = (octave - 1) * 12
        let whiteW: CGFloat = 40
        let whiteH: CGFloat = 58
        let blackW: CGFloat = 24
        let blackH: CGFloat = 35

        return HStack(spacing: 6) {
            Text("O\(octave)")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textMuted)
                .frame(width: 18)

            ZStack(alignment: .topLeading) {
                // White keys
                HStack(spacing: 2) {
                    ForEach(whiteSemitones, id: \.self) { semi in
                        let noteIdx = baseIdx + semi
                        let isSelected = activeNoteIndex == noteIdx
                        Button {
                            let p = PeriodTable.period(forNoteIndex: noteIdx)
                            vm.setCellNote(row: row, channel: channel, period: p)
                            onDismiss()
                        } label: {
                            VStack {
                                Spacer()
                                Text(PeriodTable.noteString(forNoteIndex: noteIdx))
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(isSelected ? .black : StudioTheme.textSecondary)
                                    .padding(.bottom, 4)
                            }
                            .frame(width: whiteW - 2, height: whiteH)
                            .background(isSelected ? StudioTheme.cyan : Color(white: 0.86))
                            .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Black keys
                ForEach(blackKeys, id: \.semitone) { bk in
                    let noteIdx = baseIdx + bk.semitone
                    let isSelected = activeNoteIndex == noteIdx
                    let xOffset = CGFloat(bk.afterWhiteIdx + 1) * whiteW - (blackW / 2.0) - 1
                    Button {
                        let p = PeriodTable.period(forNoteIndex: noteIdx)
                        vm.setCellNote(row: row, channel: channel, period: p)
                        onDismiss()
                    } label: {
                        VStack {
                            Spacer()
                            Text(PeriodTable.noteNames[bk.semitone])
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundStyle(isSelected ? .black : StudioTheme.textSecondary)
                                .padding(.bottom, 3)
                        }
                        .frame(width: blackW, height: blackH)
                        .background(isSelected ? StudioTheme.amber : StudioTheme.windowBg)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black, lineWidth: 1))
                        .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                    .offset(x: xOffset, y: 0)
                }
            }
            .frame(width: whiteW * 7, height: whiteH, alignment: .topLeading)
        }
    }
}
