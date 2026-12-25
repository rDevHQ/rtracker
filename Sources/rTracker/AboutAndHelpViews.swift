import SwiftUI
import AppKit

// MARK: - About Window

struct AboutView: View {
    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.2"
    }

    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    private var copyright: String {
        Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
            ?? "Copyright © Robert Gustavsson"
    }

    var body: some View {
        VStack(spacing: 16) {
            // App Icon
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 88, height: 88)
                .shadow(color: StudioTheme.cyan.opacity(0.25), radius: 12, y: 4)

            // Title & Version
            VStack(spacing: 4) {
                Text("rTracker")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(StudioTheme.textPrimary)

                Text("Version \(appVersion) (\(buildNumber))")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(StudioTheme.cyan)

                Text("Native macOS Amiga-inspired music tracker")
                    .font(.system(size: 12.5))
                    .foregroundStyle(StudioTheme.textSecondary)
                    .padding(.top, 2)
            }

            // Technical Specs Card
            VStack(alignment: .leading, spacing: 8) {
                AboutInfoRow(label: "ENGINE", value: "TrackerCore · PAL Paula · 4–16 Channels")
                AboutInfoRow(label: "FORMATS", value: "MOD (M.K. / xCHN / ST15), MED, XM, S3M")
                AboutInfoRow(label: "AUDIO", value: "CoreAudio · CoreMIDI · WAV & Stems Export")
                AboutInfoRow(label: "LICENSE", value: "GNU General Public License v3.0 (GPLv3)")
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(StudioTheme.panelBg)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(StudioTheme.border, lineWidth: 1)
            )
            .cornerRadius(8)

            // Links
            HStack(spacing: 10) {
                Button {
                    if let url = URL(string: "https://github.com/rDevHQ/rtracker") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)

                Button {
                    if let url = URL(string: "https://www.buymeacoffee.com/ragonline") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    Label("Buy Me a Beer", systemImage: "heart.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(StudioTheme.amber.opacity(0.85))
            }

            Text(copyright)
                .font(.system(size: 10.5))
                .foregroundStyle(StudioTheme.textMuted)
                .padding(.top, 2)
        }
        .padding(24)
        .frame(width: 400)
        .background(StudioTheme.windowBg)
        .preferredColorScheme(.dark)
    }
}

private struct AboutInfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.textMuted)
                .frame(width: 62, alignment: .trailing)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(StudioTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Help Window

private enum HelpSection: String, CaseIterable, Identifiable {
    case gettingStarted = "Getting Started"
    case shortcuts = "Keyboard Shortcuts"
    case effects = "ProTracker Effects"
    case formatsAudio = "Formats & Audio"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .gettingStarted: return "sparkles"
        case .shortcuts: return "keyboard"
        case .effects: return "wand.and.stars"
        case .formatsAudio: return "waveform"
        }
    }
}

struct HelpView: View {
    @State private var selectedSection: HelpSection = .gettingStarted
    @State private var effectFilter: String = ""

    var body: some View {
        HStack(spacing: 0) {
            // Left Sidebar
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 24, height: 24)
                    Text("rTracker Help")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.textPrimary)
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)
                .padding(.bottom, 10)

                Divider().overlay(StudioTheme.border)
                    .padding(.bottom, 6)

                ForEach(HelpSection.allCases) { section in
                    let isSelected = selectedSection == section
                    Button {
                        selectedSection = section
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: section.icon)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(isSelected ? StudioTheme.cyan : StudioTheme.textSecondary)
                                .frame(width: 18)
                            Text(section.rawValue)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(isSelected ? StudioTheme.cyan.opacity(0.14) : Color.clear)
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8)
                }

                Spacer()

                Divider().overlay(StudioTheme.border)

                VStack(alignment: .leading, spacing: 6) {
                    Button {
                        if let url = URL(string: "https://github.com/rDevHQ/rtracker") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Label("GitHub Docs & Releases", systemImage: "arrow.up.right.square")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(StudioTheme.cyan)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
            }
            .frame(width: 196)
            .background(StudioTheme.panelBg)
            .overlay(
                Rectangle()
                    .frame(width: 1)
                    .foregroundStyle(StudioTheme.border),
                alignment: .trailing
            )

            // Main Content Area
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedSection {
                    case .gettingStarted:
                        gettingStartedContent
                    case .shortcuts:
                        shortcutsContent
                    case .effects:
                        effectsContent
                    case .formatsAudio:
                        formatsAudioContent
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(StudioTheme.windowBg)
        }
        .frame(minWidth: 700, minHeight: 520)
        .preferredColorScheme(.dark)
    }

    // MARK: - Section 1: Getting Started

    private var gettingStartedContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HelpHeader(
                title: "Welcome to rTracker",
                subtitle: "Classic Amiga NoiseTracker / ProTracker workflow in a modern widescreen macOS studio."
            )

            HelpCard(title: "3-Column Studio Workspace") {
                HelpBullet(lead: "Song Order (Left):", text: "Arrange the sequence of 64-row patterns, duplicate or reorder entries, and label song sections (Intro, Verse, Chorus, Drop).")
                HelpBullet(lead: "Pattern Editor (Center):", text: "Edit notes, samples, and hex effects (e.g. C-2 01 C40) with live per-channel Paula oscilloscopes, Mute (M), Solo (S), and click-row playhead scrubbing.")
                HelpBullet(lead: "Sample Bank & Inspector (Right):", text: "Browse all 31 sample slots, audition on the 3-octave piano, drag loop points with zero-crossing snap, draw chip waveforms, run DSP, or sample live audio/hardware synths.")
                HelpBullet(lead: "Resizable Columns:", text: "Drag the vertical dividers between columns to adjust widths. Double-click any divider to reset.")
            }

            HelpCard(title: "Playback, Edit Mode & Live Recording") {
                HelpBullet(lead: "Play / Stop:", text: "Press Space to play or stop the song, or Shift+Space to loop the current pattern.")
                HelpBullet(lead: "Edit Mode (Esc):", text: "Toggle Edit Mode with Esc. When stopped, pressing QWERTY piano keys or MIDI notes enters notes at the cursor and steps down. When playing, Edit Mode arms LIVE REC to record quantized notes onto the moving playhead.")
                HelpBullet(lead: "Inline Popovers:", text: "Click any Note, Sample, or Effect cell in the pattern grid to open a visual picker — no need to memorize hex codes.")
            }

            HelpCard(title: "Song Library, Tabs & Drag-and-Drop") {
                HelpBullet(lead: "Song Library (⌘2):", text: "Switch to Library mode to index folders of .mod, .med, .xm, and .s3m files (including classic mod.* filenames), search sample credits, manage playlists, and click Edit in Tracker.")
                HelpBullet(lead: "Multiple Tabs (⌘T):", text: "Open independent tracker modules side-by-side in native macOS window tabs, each with its own audio engine and undo history.")
                HelpBullet(lead: "Drag & Drop:", text: "Drop any .mod/.med/.xm/.s3m file onto the window to open it, or drop .wav/.aiff/.8svx audio onto any sample slot.")
            }
        }
    }

    // MARK: - Section 2: Keyboard Shortcuts

    private var shortcutsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HelpHeader(
                title: "Keyboard Shortcuts",
                subtitle: "Designed for classic NoiseTracker / ProTracker muscle memory."
            )

            HelpShortcutTable(title: "Transport & Modes", rows: [
                ("Space", "Play / Stop song"),
                ("Shift + Space", "Loop current pattern"),
                ("Esc", "Toggle Edit Mode (LIVE REC while playing) / Exit Toolbar Mode"),
                ("⌘1 / ⌘2", "Switch between Tracker Mode and Song Library"),
                ("⌘3", "Toggle Toolbar Mode (compact mini-player)"),
                ("⌘L", "Toggle Amiga A500 LED Low-Pass Filter")
            ])

            HelpShortcutTable(title: "Pattern Navigation & Selection", rows: [
                ("Arrow Keys", "Move cursor across rows, channels, and sub-columns"),
                ("⌥ + Up / Down", "Jump ±16 rows (one bar)"),
                ("Shift + Arrows", "Extend block selection (for Transpose & Interpolate)"),
                ("Tab / Shift + Tab", "Jump to next / previous channel"),
                ("Z..M / Q..P", "Two-octave QWERTY piano (lower / upper octave)"),
                ("[ / ]  or  F1–F3", "Change base octave (Octaves 1–3)"),
                ("0–9, A–F", "Enter hex digits in Sample and Effect columns"),
                ("Backspace / Delete", "Clear field / clear cell (Shift+Backspace deletes row)")
            ])

            HelpShortcutTable(title: "Editing & File Commands", rows: [
                ("⌘Z / ⌘⇧Z", "Undo / Redo"),
                ("⌘C / ⌘V", "Copy / Paste current channel"),
                ("⌘⇧C / ⌘⇧V", "Copy / Paste entire pattern"),
                ("⌘= / ⌘-", "Transpose selection or channel ±1 semitone"),
                ("⌘I", "Interpolate selected range (effects or notes)"),
                ("⌘O / ⌘S / ⌘⇧S", "Open module / Save .mod / Save .mod As..."),
                ("⌘⇧E", "Export Stereo WAV (44.1 kHz 16-bit PCM)")
            ])
        }
    }

    // MARK: - Section 3: ProTracker Effects

    private struct EffectHelpRow: Identifiable {
        let code: String
        let name: String
        let detail: String
        var id: String { code }
    }

    private static let allEffects: [EffectHelpRow] = [
        .init(code: "0xy", name: "Arpeggio", detail: "Rapidly cycles base note, +x semitones, +y semitones every tick (e.g. 037 minor, 047 major)."),
        .init(code: "1xx", name: "Portamento Up", detail: "Slides pitch up by xx period units each tick."),
        .init(code: "2xx", name: "Portamento Down", detail: "Slides pitch down by xx period units each tick."),
        .init(code: "3xx", name: "Tone Portamento", detail: "Glides smoothly toward the target note at speed xx (300 continues previous speed)."),
        .init(code: "4xy", name: "Vibrato", detail: "Pitch vibrato with speed x and depth y (400 continues previous vibrato)."),
        .init(code: "5xy", name: "Tone Porta + Vol Slide", detail: "Continues active Tone Portamento while sliding volume (+x up / -y down)."),
        .init(code: "6xy", name: "Vibrato + Vol Slide", detail: "Continues active Vibrato while sliding volume (+x up / -y down)."),
        .init(code: "7xy", name: "Tremolo", detail: "Volume oscillation with speed x and depth y."),
        .init(code: "8xx", name: "Set Panning", detail: "Sets channel stereo pan position (00 = hard left, 80 = center, FF = hard right)."),
        .init(code: "9xx", name: "Sample Offset", detail: "Starts sample playback at byte offset xx × 256 (ideal for breakbeat slicing)."),
        .init(code: "Axy", name: "Volume Slide", detail: "Slides channel volume up by x or down by y per tick."),
        .init(code: "Bxx", name: "Position Jump", detail: "Jumps immediately to song order index xx (hex)."),
        .init(code: "Cxx", name: "Set Volume", detail: "Sets channel volume directly from 00 (silent) to 40 (64 = max)."),
        .init(code: "Dxx", name: "Pattern Break", detail: "Ends the current pattern and jumps to row xx (decimal BCD, 00–63) of the next order."),
        .init(code: "E0x", name: "Amiga LED Filter", detail: "Hardware A500 3.3 kHz low-pass filter: E00 = Filter ON (LED lit), E01 = Filter OFF."),
        .init(code: "E1x / E2x", name: "Fine Porta Up / Down", detail: "Fine-adjusts pitch up (E1x) or down (E2x) by x period units on tick 0."),
        .init(code: "E5x", name: "Set Finetune", detail: "Overrides sample finetune (-8 to +7)."),
        .init(code: "E6x", name: "Pattern Loop", detail: "E60 marks loop start row; E6x loops back to that row x times."),
        .init(code: "E9x", name: "Retrigger Note", detail: "Retriggers the current note every x ticks."),
        .init(code: "EAx / EBx", name: "Fine Volume Up / Down", detail: "Adjusts volume up (EAx) or down (EBx) by x on tick 0."),
        .init(code: "ECx", name: "Note Cut", detail: "Cuts channel volume to 0 at tick x."),
        .init(code: "EDx", name: "Note Delay", detail: "Delays triggering the note on this row by x ticks (great for swing/groove)."),
        .init(code: "EEx", name: "Pattern Delay", detail: "Repeats the current row duration x extra times."),
        .init(code: "Fxx", name: "Set Speed / BPM", detail: "01–1F sets Speed (ticks per row, default 6); 20–FF sets Tempo in BPM (default 125).")
    ]

    private var filteredEffects: [EffectHelpRow] {
        let q = effectFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Self.allEffects }
        return Self.allEffects.filter {
            $0.code.lowercased().contains(q)
                || $0.name.lowercased().contains(q)
                || $0.detail.lowercased().contains(q)
        }
    }

    private var effectsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HelpHeader(
                title: "ProTracker / NoiseTracker Effects",
                subtitle: "All classic 0xy–Fxx and extended Exy commands supported by TrackerCore."
            )

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(StudioTheme.textMuted)
                TextField("Filter effects (e.g. vibrato, filter, E00, 9xx)...", text: $effectFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                if !effectFilter.isEmpty {
                    Button {
                        effectFilter = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(StudioTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(StudioTheme.panelBg)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(StudioTheme.border, lineWidth: 1))
            .cornerRadius(6)

            VStack(spacing: 0) {
                ForEach(Array(filteredEffects.enumerated()), id: \.element.id) { idx, fx in
                    HStack(alignment: .top, spacing: 12) {
                        Text(fx.code)
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.emerald)
                            .frame(width: 72, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(fx.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(StudioTheme.textPrimary)
                            Text(fx.detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(StudioTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(idx % 2 == 0 ? StudioTheme.panelBg : StudioTheme.elevatedBg.opacity(0.45))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioTheme.border, lineWidth: 1))
            .cornerRadius(8)
        }
    }

    // MARK: - Section 4: Formats & Audio

    private var formatsAudioContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HelpHeader(
                title: "Formats, Amiga Hardware & MIDI",
                subtitle: "Authentic PAL Paula playback combined with modern studio I/O."
            )

            HelpCard(title: "Supported Module Formats") {
                HelpBullet(lead: "Amiga .mod (Read & Write):", text: "4-channel M.K., M!K!, FLT4, 4CHN, classic 15-sample Soundtracker (ST15), and multi-channel 6CHN, 8CHN, 10CH, 12CH, 16CH — including EOF-truncated Amiga disk rips.")
                HelpBullet(lead: "Extended Import:", text: "Opens OctaMED (.med MMD0/MMD1), FastTracker II (.xm), and Scream Tracker 3 (.s3m) modules.")
                HelpBullet(lead: "Audio Samples:", text: "Import .wav, .aiff, or Amiga IFF 8SVX into any sample slot, or right-click a sample to export as .wav.")
            }

            HelpCard(title: "Amiga Hardware Sound Profiles") {
                HelpBullet(lead: "A500:", text: "Warm fixed 4.5 kHz RC analog output stage, zero-order-hold Paula resampling, and 92% classic LRRL stereo separation.")
                HelpBullet(lead: "A1200:", text: "Brighter 11 kHz output stage with crisp Paula resampling and 80% stereo separation.")
                HelpBullet(lead: "Studio:", text: "Full-bandwidth hi-fi output with linear interpolation and 70% stereo separation.")
                HelpBullet(lead: "LED Filter (⌘L):", text: "Emulates the Amiga 500 2-pole ~3.3 kHz low-pass filter, controlled manually or via E00 (ON) / E01 (OFF).")
            }

            HelpCard(title: "MIDI & Audio Export") {
                HelpBullet(lead: "MIDI Input:", text: "Play and record notes live with velocity-to-Cxx mapping. Mod Wheel (CC 1) stamps 4xy vibrato, Pitch Bend stamps 1xx/2xx slides, and Sustain (CC 64) toggles Edit Mode.")
                HelpBullet(lead: "MIDI Clock & Synth Sequencing:", text: "Send 24 PPQN MIDI Clock + Start/Stop and route individual sample slots to external hardware synths.")
                HelpBullet(lead: "WAV & Stems Export:", text: "Export the full mix as 44.1 kHz 16-bit Stereo WAV (⌘⇧E) or render individual per-channel WAV stems from the File menu.")
            }
        }
    }
}

// MARK: - Help UI Building Blocks

private struct HelpHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(StudioTheme.textPrimary)
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(StudioTheme.textSecondary)
        }
    }
}

private struct HelpCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.cyan)
            VStack(alignment: .leading, spacing: 8) {
                content
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StudioTheme.panelBg)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioTheme.border, lineWidth: 1))
        .cornerRadius(8)
    }
}

private struct HelpBullet: View {
    let lead: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(StudioTheme.amber)
                .frame(width: 5, height: 5)
                .padding(.top, 5)
            (Text(lead + " ")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(StudioTheme.textPrimary)
            + Text(text)
                .font(.system(size: 12))
                .foregroundColor(StudioTheme.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct HelpShortcutTable: View {
    let title: String
    let rows: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.cyan)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    HStack(spacing: 12) {
                        Text(row.0)
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.amber)
                            .frame(width: 155, alignment: .leading)
                        Text(row.1)
                            .font(.system(size: 12))
                            .foregroundStyle(StudioTheme.textPrimary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(idx % 2 == 0 ? StudioTheme.panelBg : StudioTheme.elevatedBg.opacity(0.45))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(StudioTheme.border, lineWidth: 1))
            .cornerRadius(8)
        }
    }
}
