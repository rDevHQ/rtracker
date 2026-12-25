import SwiftUI
import TrackerCore

/// Sleek macOS dark studio top bar inspired by NoiseTracker's top control deck,
/// expanded cleanly for widescreen displays.
struct TransportBarView: View {
    @ObservedObject var vm: TrackerViewModel
    @State private var showMIDIPopover = false

    private let channelOptions = [4, 6, 8, 12, 16]

    var body: some View {
        HStack(spacing: 12) {
            // Brand + Song Title
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(vm.isPlaying ? StudioTheme.cyan : StudioTheme.textMuted)
                        .frame(width: 7, height: 7)
                        .shadow(color: vm.isPlaying ? StudioTheme.cyan.opacity(0.8) : .clear, radius: 4)
                    Text("rTracker")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.textPrimary)
                }

                // Workspace Mode Switch: TRACKER | LIBRARY
                HStack(spacing: 2) {
                    ForEach(WorkspaceMode.allCases, id: \.self) { mode in
                        let isActive = vm.workspaceMode == mode
                        Button {
                            vm.workspaceMode = mode
                        } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(isActive ? .black : StudioTheme.textSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(isActive ? StudioTheme.cyan : Color.clear)
                                .cornerRadius(4.5)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(StudioTheme.insetBg)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(6)
                .help("Switch between Tracker Editor (Cmd+1) and Song Library (Cmd+2)")

                TextField("Song Title", text: Binding(
                    get: { vm.module.title },
                    set: {
                        vm.module.title = String($0.prefix(20))
                        vm.engine.syncModule(vm.module)
                    }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(StudioTheme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(width: 175)
                .background(StudioTheme.insetBg)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(6)
            }

            Divider().frame(height: 24).overlay(StudioTheme.border)

            // Transport Controls (Play Song, Play Pattern, Stop, Record/Edit)
            HStack(spacing: 4) {
                TransportButton(
                    icon: "play.fill",
                    label: "SONG",
                    isActive: vm.isPlaying,
                    activeColor: StudioTheme.cyan,
                    help: "Play Song (Space)"
                ) {
                    vm.playSong()
                }

                TransportButton(
                    icon: "repeat",
                    label: "PAT",
                    isActive: false,
                    activeColor: StudioTheme.emerald,
                    help: "Loop Current Pattern (Shift+Space)"
                ) {
                    vm.playPattern()
                }

                TransportButton(
                    icon: "stop.fill",
                    label: "STOP",
                    isActive: false,
                    activeColor: StudioTheme.textSecondary,
                    help: "Stop Playback"
                ) {
                    vm.stop()
                }

                TransportButton(
                    icon: "record.circle.fill",
                    label: "EDIT",
                    isActive: vm.isEditMode,
                    activeColor: StudioTheme.coral,
                    help: "Toggle Edit / Record Mode (Esc)"
                ) {
                    vm.toggleEditMode()
                }
            }

            Divider().frame(height: 24).overlay(StudioTheme.border)

            // NoiseTracker-style LCD Readouts (POS, PAT, BPM, SPD, OCT, STEP)
            HStack(spacing: 6) {
                LCDCounter(
                    label: "POS",
                    value: String(format: "%02X/%02X", vm.selectedOrderIndex, max(0, vm.module.orders.count - 1)),
                    accent: StudioTheme.cyan
                )
                LCDCounter(
                    label: "PAT",
                    value: String(format: "%02X", vm.editingPatternIndex),
                    accent: StudioTheme.amber
                )
                LCDCounter(
                    label: "TIME",
                    value: "\(vm.formattedElapsedTime)/\(vm.formattedTotalTime)",
                    accent: StudioTheme.textPrimary
                )
                LCDStepper(
                    label: "BPM",
                    value: "\(vm.liveBPM)",
                    accent: StudioTheme.textPrimary,
                    onDecrement: { vm.updateInitialBPM(vm.module.initialBPM - 1) },
                    onIncrement: { vm.updateInitialBPM(vm.module.initialBPM + 1) }
                )
                LCDStepper(
                    label: "SPD",
                    value: String(format: "%02d", vm.liveSpeed),
                    accent: StudioTheme.textPrimary,
                    onDecrement: { vm.updateInitialSpeed(vm.module.initialSpeed - 1) },
                    onIncrement: { vm.updateInitialSpeed(vm.module.initialSpeed + 1) }
                )
                LCDStepper(
                    label: "OCT",
                    value: "\(vm.baseOctave)",
                    accent: StudioTheme.emerald,
                    onDecrement: { vm.baseOctave = max(1, vm.baseOctave - 1) },
                    onIncrement: { vm.baseOctave = min(3, vm.baseOctave + 1) }
                )
                LCDStepper(
                    label: "STEP",
                    value: "\(vm.editStep)",
                    accent: StudioTheme.violet,
                    onDecrement: { vm.editStep = max(0, vm.editStep - 1) },
                    onIncrement: { vm.editStep = min(8, vm.editStep + 1) }
                )
            }

            Spacer(minLength: 8)

            // Channel Count Picker (4 / 6 / 8 / 12 / 16 CH)
            Menu {
                ForEach(channelOptions, id: \.self) { count in
                    Button {
                        vm.setChannelCount(count)
                    } label: {
                        HStack {
                            Text("\(count) Channels (\(ModFormatTag.defaultTag(channelCount: count, patternCount: vm.module.patterns.count).rawValue))")
                            if vm.module.channelCount == count {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(vm.module.channelCount) CH")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(StudioTheme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(StudioTheme.elevatedBg)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
                .cornerRadius(6)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Change number of tracker channels (4 to 16)")

            // MIDI Clock & Hardware Synth Routing Button
            Button {
                showMIDIPopover.toggle()
            } label: {
                HStack(spacing: 4) {
                    Circle()
                        .fill(vm.isMIDIOutActive ? StudioTheme.emerald : StudioTheme.textMuted.opacity(0.5))
                        .frame(width: 6, height: 6)
                        .shadow(color: vm.isMIDIOutActive ? StudioTheme.emerald : .clear, radius: 4)
                    Text("MIDI")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(vm.isMIDIOutActive ? StudioTheme.emerald : StudioTheme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(vm.isMIDIOutActive ? StudioTheme.emerald.opacity(0.14) : StudioTheme.elevatedBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(vm.isMIDIOutActive ? StudioTheme.emerald.opacity(0.45) : StudioTheme.border, lineWidth: 1)
                )
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
            .help("MIDI Clock Out (24 PPQN), Hardware Synth Routing, and MIDI CC Mappings")
            .popover(isPresented: $showMIDIPopover, arrowEdge: .bottom) {
                MIDISettingsPopover(vm: vm)
            }

            // Amiga Hardware Profile Picker (A500 / A1200 / Studio)
            Menu {
                ForEach(AmigaHardwareProfile.allCases) { profile in
                    Button {
                        vm.applyHardwareProfile(profile)
                    } label: {
                        HStack {
                            Text(profile.rawValue)
                            if vm.hardwareProfile == profile {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(vm.hardwareProfile.rawValue.uppercased())
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8.5, weight: .semibold))
                }
                .foregroundStyle(vm.hardwareProfile == .studio ? StudioTheme.textPrimary : StudioTheme.amber)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(vm.hardwareProfile == .studio ? StudioTheme.elevatedBg : StudioTheme.amber.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(vm.hardwareProfile == .studio ? StudioTheme.border : StudioTheme.amber.opacity(0.4), lineWidth: 1)
                )
                .cornerRadius(6)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Amiga Hardware Output Profile: A500 (warm 4.5kHz + crisp), A1200 (11kHz + crisp), or Clean Studio")

            // Amiga LED Filter Toggle
            Button {
                vm.ledFilterEnabled.toggle()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(vm.ledFilterEnabled ? StudioTheme.coral : StudioTheme.textMuted.opacity(0.5))
                        .frame(width: 6, height: 6)
                        .shadow(color: vm.ledFilterEnabled ? StudioTheme.coral : .clear, radius: 4)
                    Text("LED")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                }
                .foregroundStyle(vm.ledFilterEnabled ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(vm.ledFilterEnabled ? StudioTheme.coral.opacity(0.16) : StudioTheme.elevatedBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(vm.ledFilterEnabled ? StudioTheme.coral.opacity(0.5) : StudioTheme.border, lineWidth: 1)
                )
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
            .help("Amiga A500 Low-Pass LED Filter (~3.3 kHz)")

            // Master Volume + Stereo VU
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MASTER")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.textSecondary)
                    Slider(value: $vm.masterVolume, in: 0...1.2)
                        .controlSize(.mini)
                        .frame(width: 66)
                        .tint(StudioTheme.cyan)
                }

                StereoMasterMeter(peakL: vm.masterPeakL, peakR: vm.masterPeakR)
            }

            Divider().frame(height: 24).overlay(StudioTheme.border)

            // Quick File Buttons
            HStack(spacing: 4) {
                Button {
                    vm.openModPanel()
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 26)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help("Open .mod File (Cmd+O)")

                Button {
                    vm.saveMod()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 26)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help("Save .mod File (Cmd+S)")

                Button {
                    vm.toggleToolbarMode()
                } label: {
                    Image(systemName: "rectangle.compress.vertical")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(StudioTheme.cyan)
                        .frame(width: 28, height: 26)
                        .background(StudioTheme.elevatedBg)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.cyan.opacity(0.35), lineWidth: 1))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help("Minimize to Toolbar Mode (Cmd+3)")
            }

            Divider().frame(height: 24).overlay(StudioTheme.border)

            // Support / Buy Me a Beer Pill
            BeerSupportButton()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(StudioTheme.panelBg)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(StudioTheme.border),
            alignment: .bottom
        )
    }
}

private struct TransportButton: View {
    let icon: String
    let label: String
    let isActive: Bool
    let activeColor: Color
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                Text(label)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(isActive ? Color.black : StudioTheme.textPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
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

private struct LCDCounter: View {
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textSecondary)
            Text(value)
                .font(StudioTheme.lcdFont)
                .foregroundStyle(accent)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(StudioTheme.insetBg)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(6)
    }
}

private struct LCDStepper: View {
    let label: String
    let value: String
    let accent: Color
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.textSecondary)
                Text(value)
                    .font(StudioTheme.lcdFont)
                    .foregroundStyle(accent)
            }
            VStack(spacing: 1) {
                Button(action: onIncrement) {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 14, height: 11)
                }
                .buttonStyle(.plain)
                Button(action: onDecrement) {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 14, height: 11)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(StudioTheme.insetBg)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(6)
    }
}

private struct StereoMasterMeter: View {
    let peakL: Float
    let peakR: Float

    var body: some View {
        VStack(spacing: 3) {
            meterBar(level: peakL)
            meterBar(level: peakR)
        }
        .frame(width: 44, height: 14)
        .padding(4)
        .background(StudioTheme.insetBg)
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(5)
    }

    private func meterBar(level: Float) -> some View {
        GeometryReader { geo in
            let w = geo.size.width * CGFloat(min(1.0, max(0.0, level)))
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.06))
                RoundedRectangle(cornerRadius: 1.5)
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
        .frame(height: 4)
    }
}

private struct BeerSupportButton: View {
    @State private var isHovering = false
    private let url = URL(string: "https://www.buymeacoffee.com/ragonline")!

    var body: some View {
        Button {
            NSWorkspace.shared.open(url)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "mug.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text("Beer")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(StudioTheme.amber)
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(StudioTheme.amber.opacity(isHovering ? 0.24 : 0.14))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(StudioTheme.amber.opacity(isHovering ? 0.72 : 0.45), lineWidth: 1)
            )
            .cornerRadius(6)
            .shadow(color: StudioTheme.amber.opacity(isHovering ? 0.22 : 0.08), radius: 6)
            .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .help("rTracker is free forever — buy the author a beer!")
    }
}
