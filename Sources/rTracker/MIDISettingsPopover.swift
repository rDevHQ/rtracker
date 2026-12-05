import SwiftUI
import TrackerCore

/// Popover for configuring 24 PPQN MIDI Clock Sync, per-sample Hardware Synth MIDI Out routing,
/// and viewing live MIDI CC controller mappings.
struct MIDISettingsPopover: View {
    @ObservedObject var vm: TrackerViewModel

    @State private var destinations: [MIDIDestinationInfo] = []

    private var currentRoute: MIDISampleRoute? {
        vm.midiSampleRoutes[vm.selectedSample]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(vm.isMIDIOutActive ? StudioTheme.emerald : StudioTheme.textMuted)
                        .frame(width: 7, height: 7)
                    Text("MIDI CLOCK & SYNTH ROUTING")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textPrimary)
                }
                Spacer()
                Button {
                    destinations = AudioSampler.availableMIDIDestinations()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 22, height: 20)
                        .background(StudioTheme.elevatedBg)
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
                .help("Refresh MIDI destinations")
            }

            Divider().overlay(StudioTheme.border)

            // 1. MIDI Clock Sync (24 PPQN + Start/Stop)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Toggle(isOn: Binding(
                        get: { vm.midiClockEnabled },
                        set: { vm.setMIDIClock(enabled: $0, destinationIndex: vm.midiClockDestination) }
                    )) {
                        Text("SEND MIDI CLOCK (24 PPQN + START/STOP)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.textPrimary)
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)

                    Spacer()

                    Text("\(vm.liveBPM) BPM")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.cyan)
                }

                Picker("", selection: Binding(
                    get: { vm.midiClockDestination },
                    set: { vm.setMIDIClock(enabled: vm.midiClockEnabled, destinationIndex: $0) }
                )) {
                    Text("All Connected MIDI Outputs").tag(-1)
                    ForEach(destinations) { dest in
                        Text(dest.name).tag(dest.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .disabled(!vm.midiClockEnabled)
            }

            Divider().overlay(StudioTheme.border)

            // 2. Sequence Hardware Synth from Selected Sample Slot
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(String(format: "MIDI OUT FOR SAMPLE #%02X", vm.selectedSample))
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.amber)
                    Spacer()
                    if currentRoute != nil {
                        Button("CLEAR") {
                            vm.setMIDISampleRoute(sampleNumber: vm.selectedSample, route: nil)
                        }
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.coral)
                        .buttonStyle(.plain)
                    }
                }

                Text("Notes using this sample slot in the pattern will sequence your hardware synth in sync with Paula audio.")
                    .font(.system(size: 10))
                    .foregroundStyle(StudioTheme.textSecondary)

                Picker("", selection: Binding(
                    get: { currentRoute?.destinationIndex ?? -1 },
                    set: { newDest in
                        if newDest < 0 {
                            vm.setMIDISampleRoute(sampleNumber: vm.selectedSample, route: nil)
                        } else {
                            let existing = currentRoute ?? MIDISampleRoute(destinationIndex: newDest, midiChannel: 0, octaveOffset: 0)
                            vm.setMIDISampleRoute(
                                sampleNumber: vm.selectedSample,
                                route: MIDISampleRoute(destinationIndex: newDest, midiChannel: existing.midiChannel, octaveOffset: existing.octaveOffset)
                            )
                        }
                    }
                )) {
                    Text("None (Internal Paula Sample Only)").tag(-1)
                    ForEach(destinations) { dest in
                        Text("Synth: \(dest.name)").tag(dest.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                if let route = currentRoute {
                    HStack(spacing: 12) {
                        Stepper(
                            "MIDI Ch \(Int(route.midiChannel) + 1)",
                            value: Binding(
                                get: { Int(route.midiChannel) + 1 },
                                set: { ch in
                                    var updated = route
                                    updated.midiChannel = UInt8(max(0, min(15, ch - 1)))
                                    vm.setMIDISampleRoute(sampleNumber: vm.selectedSample, route: updated)
                                }
                            ),
                            in: 1...16
                        )
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .controlSize(.mini)

                        Spacer()

                        Stepper(
                            "Oct \(route.octaveOffset >= 0 ? "+\(route.octaveOffset)" : "\(route.octaveOffset)")",
                            value: Binding(
                                get: { route.octaveOffset },
                                set: { oct in
                                    var updated = route
                                    updated.octaveOffset = max(-2, min(2, oct))
                                    vm.setMIDISampleRoute(sampleNumber: vm.selectedSample, route: updated)
                                }
                            ),
                            in: -2...2
                        )
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .controlSize(.mini)
                    }
                }
            }

            Divider().overlay(StudioTheme.border)

            // 3. MIDI Controller / CC Mapping Reference
            VStack(alignment: .leading, spacing: 4) {
                Text("MIDI CONTROLLER MAPPINGS (ACTIVE)")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)

                Group {
                    ccRow("Mod Wheel (CC 1)", "Stamps 4xy Vibrato in Edit Mode")
                    ccRow("Pitch Bend", "Stamps 1xx / 2xx Pitch Slide in Edit Mode")
                    ccRow("Sustain Pedal (CC 64)", "Toggle Edit / Record Mode")
                    ccRow("CC 7 / CC 10", "Master Volume / Stereo Separation")
                    ccRow("Filter Knob (CC 74)", "Toggle Amiga A500 LED Filter")
                }
            }
        }
        .padding(12)
        .frame(width: 360)
        .background(StudioTheme.panelBg)
        .onAppear {
            destinations = AudioSampler.availableMIDIDestinations()
        }
    }

    private func ccRow(_ lhs: String, _ rhs: String) -> some View {
        HStack {
            Text(lhs)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(StudioTheme.cyan)
            Spacer()
            Text(rhs)
                .font(.system(size: 10))
                .foregroundStyle(StudioTheme.textSecondary)
        }
    }
}
