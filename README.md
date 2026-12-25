<p align="center">
  <img src="assets/icon.svg" width="84" height="84" alt="rTracker icon">
</p>

<h1 align="center">rTracker</h1>

<p align="center">
  <strong>A native macOS Amiga-inspired music tracker built with Swift, SwiftUI, CoreAudio, and CoreMIDI.</strong><br>
  Classic <strong>NoiseTracker / ProTracker / Soundtracker</strong> muscle memory — reimagined in a sleek widescreen dark studio UI.
</p>

<p align="center">
  <a href="https://www.buymeacoffee.com/ragonline"><img src="https://img.buymeacoffee.com/button-api/?text=Buy me a beer&emoji=🍺&slug=ragonline&button_colour=FFDD00&font_colour=000000&font_family=Cookie&outline_colour=000000&coffee_colour=ffffff" alt="Buy me a beer" /></a>
</p>

---

## Inspiration & Heritage

In the late 1980s and early 1990s, the Commodore Amiga's **Paula** sound chip and the **Ultimate Soundtracker → NoiseTracker → ProTracker** family defined an entire era of computer music. Working within four 8-bit DMA channels taught a whole generation of musicians creative tricks — single-channel interleaved drums, `0xy` chiptune arpeggios, `Cxx` volume-decay echoes, and hand-drawn chip waveforms.

**rTracker** is built so anyone who grew up with NoiseTracker or ProTracker instantly feels at home, while taking full advantage of modern macOS widescreen displays, native CoreAudio low-latency synthesis, CoreMIDI hardware integration, and quality-of-life composing tools that remove the tedious parts of classic tracking without losing its soul.

---

## Key Features

### Authentic Amiga `.mod` Engine & Extended Format Support
- **Load, Edit & Save `.mod` Modules**
  - 4-channel `M.K.`, `M!K!`, `FLT4`, `4CHN`, and classic 15-sample Ultimate Soundtracker `.mod` files
  - Multi-channel `6CHN`, `8CHN`, `10CH`, `12CH`, and `16CH` — switchable live from the top transport bar
- **Import Additional Classic Formats**
  - Opens **OctaMED (`.med` MMD0/MMD1)**, **FastTracker II (`.xm`)**, and **Scream Tracker 3 (`.s3m`)** modules alongside `.mod`
  - Supports drag-and-drop onto any window/tab and double-clicking `.mod` / `.med` / `.xm` / `.s3m` files in Finder (when packaged as `rTracker.app`)
- **Real-Time Paula-Inspired Audio Engine (`TrackerCore`)**
  - Authentic PAL Paula period tables across all 16 finetunes (`-8` to `+7`) and tick-based ProTracker/NoiseTracker effect sequencer (`0xy`–`Fxx` + `Exy` extended effects)
  - Classic Amiga **LRRL** stereo panning with adjustable stereo separation (`0–100%`) and a transparent **soft-knee master limiter** so dense 8–16 channel mixes stay punchy without harsh clipping
  - **Amiga Hardware Sound Profiles**: 1-click switching between **A500** (warm fixed 4.5 kHz RC output stage + crisp Paula resampling + 92% stereo), **A1200** (brighter 11 kHz stage + crisp + 80% stereo), and **Studio** (clean hi-fi linear interpolation + 70% stereo)
  - Authentic **Amiga A500 LED Low-Pass Filter** (`~3.3 kHz`, toggleable via top bar, `Cmd+L`, or `E00`/`E01` pattern commands)
  - Built-in 4-channel demo module (**Midnight Paula**) ready to play immediately on first launch

---

### Widescreen 3-Column Dark Studio UI, Song Library Mode & Independent Tabs
- **Top-Bar Mode Switch (`TRACKER` | `LIBRARY` · `Cmd+1` / `Cmd+2`)**: Switch cleanly between the full 3-column Tracker Editor and a dedicated **DeliTracker / HippoPlayer-inspired Song Library & Jukebox**:
  - Point to one or more local folders of `.mod`, `.med`, `.xm`, or `.s3m` files (including classic Amiga `mod.*` prefix filenames) — fast header-only background indexing scans thousands of modules in milliseconds and caches the index locally.
  - Instant search across song titles, filenames, subfolders/artists, and classic **Amiga sample credits**, with format filters, **★ Favorites**, **Shuffle**, **Auto-Next**, live Paula oscilloscopes, and 1-click **Edit in Tracker**.
- **Independent macOS Window Tabs (`Cmd+T`)**: Open and edit different tracks in separate native macOS tabs — each with its own audio engine, undo history, unsaved-changes protection, keyboard focus, and live song title in the tab bar.
- **Resizable Full-Height Columns**: Drag the dividers between **Song Order**, **Pattern Editor**, and **Samples** (widths persist across launches; double-click a divider to reset).
- **Left Column — Song Order Sequencer**: Full-height pattern arrangement list with add, duplicate, remove, reorder (`↑`/`↓`), per-channel **activity minimap** bars, and right-click section labels (`Intro`, `Verse`, `Chorus`, `Break`, `Drop`, `Outro`).
- **Center Column — Responsive Pattern Editor + Docked Per-Channel Paula Scopes**:
  - Every channel's live oscilloscope, peak VU meter, `L`/`R` pan badge, and **Mute (`M`) / Solo (`S`)** controls sit pixel-aligned 1-to-1 directly above its pattern column.
  - 64-row hex grid (`00`–`3F`) in classic `C-2 01 C40` format with beat/bar shading, crisp channel dividers, click-row playhead scrubbing, 16-row **Bar Loop**, and playhead tracking (`FOLLOW`).
  - Visual volume sparkbars along the bottom of `Cxx` cells and instant plain-English hover tooltips on every cell.
- **Right Column — Sample Inspector, Live Audition Piano & 31-Sample Bank**:
  - Full 31-slot sample list (with byte sizes, default volumes, loop badges, and `MIDI` route indicators).
  - Live **3-Octave Audition Piano (`C-1`–`B-3`)** docked directly above the waveform: click or drag-glissando to play without editing the pattern, with live key highlighting from QWERTY/MIDI and second-press toggle stop for looped samples.

---

### Interactive Composing & Pattern Tools
- **Inline Pattern Popovers** (no more memorizing hex codes!):
  - **Click any Effect cell** (or click **FX PICKER**) → searchable, categorized catalog of all ProTracker/NoiseTracker effects with plain-English descriptions, live parameter sliders, BCD row helpers, and quick presets (e.g., `Minor 37`, `Major 47`, `Oct 0C` for `0xy` Arpeggio).
  - **Click any Sample cell** → sample browser with mini waveforms, byte sizes, and live audition buttons.
  - **Click any Note cell** → 3-octave visual piano picker with live audition.
- **Real-Time Quantized Live Recording**: Arm **EDIT** while playback is running (`LIVE REC`) to jam notes from your QWERTY or MIDI keyboard straight onto the live playhead row.
- **Block Selection & Smart Interpolation**: Hold `Shift + Arrow Keys` to select a range of rows/channels, then click **INTERP** (`Cmd+I`) to smoothly interpolate matching effects (e.g., `C00 → C40` fade-in, `800 → 8FF` pan sweep) or note pitches.
- **Amiga Echo Generator (`ECHO`)**: One-click classic ProTracker decaying `Cxx` echoes on empty rows (configurable row delay, tap count, decay %, same or next channel) without overwriting existing notes.
- **Chord & Arpeggio Helper (`CHORD`)**: Pick a root, octave, and chord quality (`Minor`, `Major`, `Sus4`, `Min7`, `Maj7`, `Dom7`, `Octave`, etc.) and either stamp a 1-channel `0xy` chiptune arpeggio or spread the chord across adjacent channels.

---

### Interactive Sample Editor, Freehand Wave Drawer & Hardware Synth Sampler
- **Draggable Loop Points with Zero-Crossing Snap**: Enable **LOOP** and drag the `L` (start) and `E` (end) markers directly on the waveform — automatically snapped to zero-crossings to eliminate loop clicks.
- **Freehand ProTracker Wave Drawing (`DRAW`)**: Paint custom 8-bit chip waveforms directly onto the sample canvas with your mouse (auto-initializes a 64-byte looped wave on empty slots).
- **One-Click Sample DSP & Amiga Breakbeat Slicer (`SLICE`)**: `NORM` (Normalize), `FADE IN`, `FADE OUT`, `REV` (Reverse), `TRIM` (Trim Silence), `+3dB` Boost, and **SLICE** (4 / 8 / 16 even or transient slices → stamp `9xx` offsets straight into the pattern or split into consecutive sample slots).
- **Sample Import, Drag-and-Drop, Export & Retro Amiga Library (`LIB`)**: Drag `.wav`, `.aiff`, or Amiga IFF `8SVX` files directly onto any of the 31 sample slots, right-click any sample to **Export as `.wav`**, or load from 16 built-in ST-01/ST-02-inspired drums, basses, rave/house chord stabs, chip leads, and looped pads.
- **Hardware Synth & Audio Sampler (`REC`)**:
  - Choose any CoreAudio input device (audio interface, USB audio synth, or mic) and input channel (`Mix`, `Ch 1 (L)`, `Ch 2 (R)`).
  - **Live Input Monitoring (`MON`)** to audition your synth through `rTracker` while dialing in patches and levels.
  - **Threshold Auto-Trigger ("Wait for Audio Transient")** with a **15 ms pre-roll buffer** so punchy attacks are never clipped.
  - **MIDI Auto-Trigger & Multi-Note / Drum-Kit Batch Mode**: Automatically fire 1 to 8 consecutive MIDI notes to your hardware synth, capture each note at 16.5 kHz 8-bit PCM, auto-trim, normalize, and fill consecutive sample slots hands-free.

---

### MIDI Clock Sync, Hardware Synth Sequencing & Audio Export
- **MIDI Clock Out (24 PPQN + Start/Stop)**: Click **MIDI** in the top bar to sync hardware synth arpeggiators, delays, and drum machines tightly to `rTracker`'s live BPM (tracking `Fxx` tempo changes automatically).
- **Sequence External Hardware Synths from the Pattern Grid**: Route any sample slot (`#01..#1F`) to a CoreMIDI destination, MIDI channel (`1–16`), and octave offset (`-2..+2`). Notes trigger your hardware synth in lockstep with Paula audio, `Cxx` maps to velocity/CC7, and `ECx` / Stop sends clean Note-Offs.
- **CoreMIDI Keyboard & Controller Input**:
  - Play and record notes live (with velocity-to-`Cxx` mapping).
  - **Mod Wheel (`CC 1`)** → stamps `4xy` Vibrato in Edit Mode.
  - **Pitch Bend** → stamps `1xx` / `2xx` Pitch Slide in Edit Mode.
  - **Sustain Pedal (`CC 64`)** → toggles Edit Mode hands-free.
  - **`CC 7` / `CC 10` / `CC 74`** → Master Volume, Stereo Separation, and Amiga A500 LED Filter.
- **Offline Audio Export**:
  - **Stereo WAV (`Cmd+Shift+E`)**: Renders the full song cleanly through the offline Paula engine to 44.1 kHz, 16-bit stereo PCM `.wav`.
  - **Per-Channel WAV Stems**: Renders each channel individually into its own `.wav` stem for DAW mixing.

---

## Keyboard Shortcuts

### Pattern Editor (Center Column)
| Shortcut | Action |
|---|---|
| `Space` | Play / Stop song |
| `Shift + Space` | Loop current pattern |
| `Esc` | Toggle Edit / Record mode (`LIVE REC` while playing) |
| `Arrow Keys` | Move cursor (`Option + Up/Down` jumps ±16 rows) |
| `Shift + Arrow Keys` | Extend block selection (for Transpose & Interpolate) |
| `Tab` / `Shift + Tab` | Next / Previous channel |
| `Z..M` / `Q..P` | Classic two-octave NoiseTracker/ProTracker QWERTY piano |
| `0–9`, `A–F` | Enter hex digits in Sample / Effect columns |
| `[` / `]` or `F1–F3` | Change base octave (`1–3`) |
| `Backspace` / `Delete` | Clear current field / clear entire cell (`Shift+Backspace` deletes row) |
| `Cmd + I` | Interpolate selected range (effects or notes) |
| `Cmd + Z` / `Cmd + Shift + Z` | Undo / Redo |
| `Cmd + C` / `Cmd + V` | Copy / Paste channel (`Cmd+Shift+C/V` for entire pattern) |
| `Cmd + =` / `Cmd + -` | Transpose selection or channel ±1 semitone |

### Samples Column (Right Column)
| Shortcut | Action |
|---|---|
| `Up` / `Down` | Navigate Samples `01–1F` |
| `Space` / `Return` | Audition highlighted sample (second press stops looped samples) |
| `Z..M` / `Q..P` | Pitch-play the highlighted sample on the live audition piano |
| `Left` / `Esc` | Stop preview & return focus to Pattern Editor |

### Song Order Column (Left Column)
| Shortcut | Action |
|---|---|
| `Up` / `Down` | Navigate order positions |
| `Left` / `Right` | Decrement / increment pattern number at selected position |
| `Space` | Play / Stop song from selected order |
| `Return` / `Esc` | Return focus to Pattern Editor |

### Global & File Commands
| Shortcut | Action |
|---|---|
| `Cmd + T` / `Cmd + N` | Open a new independent track tab / window |
| `Cmd + O` | Open module (`.mod`, `.xm`, `.s3m`) |
| `Cmd + S` / `Cmd + Shift + S` | Save `.mod` / Save `.mod` As |
| `Cmd + Shift + E` | Export Stereo WAV |
| `Cmd + L` | Toggle Amiga A500 LED Filter |

---

## Supported ProTracker / NoiseTracker Effects

| Code | Effect | Description |
|---|---|---|
| `0xy` | **Arpeggio** | Rapidly cycles base note, `+x`, and `+y` semitones |
| `1xx` / `2xx` | **Slide Up / Down** | Portamento pitch up or down by `xx` per tick |
| `3xx` | **Tone Portamento** | Glide smoothly toward the row's note at speed `xx` |
| `4xy` | **Vibrato** | Pitch modulation (`x` = speed, `y` = depth) |
| `5xy` / `6xy` | **Porta / Vib + Vol Slide** | Continue tone portamento or vibrato while sliding volume |
| `7xy` | **Tremolo** | Volume modulation (`x` = speed, `y` = depth) |
| `8xx` | **Set Panning** | Position channel in stereo (`00` Left · `80` Center · `FF` Right) |
| `9xx` | **Sample Offset** | Start sample playback at `xx × 256` bytes |
| `Axy` | **Volume Slide** | Slide volume up (`+x`) or down (`-y`) per tick |
| `Bxx` | **Position Jump** | Jump playback to song order `xx` |
| `Cxx` | **Set Volume** | Set channel volume (`00`–`40` / `0–64`) |
| `Dxx` | **Pattern Break** | Jump to next order at BCD row `xx` |
| `E0x` | **LED Filter** | `E00` Amiga LED Filter Off / `E01` On |
| `E1x` / `E2x` | **Fine Slide Up / Down** | Nudge pitch once per row |
| `E5x` | **Set Finetune** | Override sample finetune (`-8..+7`) |
| `E6x` | **Pattern Loop** | `E60` mark loop start, `E6x` loop `x` times |
| `E9x` | **Retrigger Note** | Re-trigger sample every `x` ticks |
| `EAx` / `EBx` | **Fine Volume Up / Down** | Nudge volume once per row |
| `ECx` / `EDx` | **Note Cut / Note Delay** | Cut note or delay trigger by `x` ticks |
| `EEx` | **Pattern Delay** | Repeat current row `x` extra times |
| `Fxx` | **Set Speed / Tempo** | `01–1F` sets ticks/row; `20–FF` sets BPM (`32–255`) |

---

## Requirements & Building

- **macOS 14.0+** (Sonoma or newer)
- **Swift 5.10+ / Xcode 15+** (tested on Apple Silicon with Xcode & Swift 6)

### Run from Source
```bash
# Run the macOS app directly
swift run rTracker

# Run TrackerCore unit tests
swift test
```

### Build a Standalone `.app` or Shareable `.dmg`
Packages `build/rTracker.app` with a multi-resolution Retina `AppIcon.icns`, `.mod`/`.med`/`.xm`/`.s3m` Finder document associations, and microphone privacy metadata for the hardware synth sampler:
```bash
# Build build/rTracker.app
./scripts/build-app.sh
open build/rTracker.app

# Build shareable drag-to-Applications build/rTracker.dmg (Apple Silicon arm64)
./scripts/package-dmg.sh
```

### Build and Install for the Current User

Quit rTracker, then run this from the repository root:

```bash
./scripts/install-local.sh
```

The script uses the Xcode toolchain, builds a release, and installs and opens
`~/Applications/rTracker.app`. It saves any previous installation in a hidden
`.rTracker-backup.*` directory in `~/Applications`. Set `DEVELOPER_DIR` if Xcode
is installed somewhere other than `/Applications/Xcode.app`.

> **Note for sharing unsigned builds:** If macOS Gatekeeper warns on first launch of a downloaded `.dmg`, right-click `rTracker.app` → **Open** (or run `xattr -cr /Applications/rTracker.app` once). Pushing a Git tag like `v1.0.0` also automatically builds and attaches `rTracker.dmg` via GitHub Actions (`.github/workflows/release.yml`).

You can also open `Package.swift` directly in Xcode.

---

## Project Architecture

```text
├── Package.swift
├── scripts/
│   └── build-app.sh                 # Builds standalone release build/rTracker.app
├── Sources/
│   ├── TrackerCore/                 # Pure Swift audio, module & DSP engine
│   │   ├── PeriodTable.swift        # PAL Paula period tables (16 finetunes) & pitch math
│   │   ├── Module.swift             # TrackerModule, Pattern, Sample, duration estimator, EffectReference
│   │   ├── ModCodec.swift           # Binary .mod decoder & encoder (4–16ch + 15-sample ST)
│   │   ├── ExtendedFormatCodec.swift# FastTracker II (.xm) & Scream Tracker 3 (.s3m) importer
│   │   ├── TrackerEngine.swift      # Real-time AVAudioSourceNode Paula mixer & effect processor
│   │   ├── SampleLoader.swift       # .wav / .aiff / Amiga IFF 8SVX loader & synth generator
│   │   ├── SampleDSP.swift          # Normalize, Fade, Reverse, Trim, Zero-Crossing Snap, ST Library
│   │   ├── AudioExporter.swift      # Offline stereo WAV & per-channel stem exporter
│   │   └── DemoModuleFactory.swift  # Built-in 4-channel demo song ("Midnight Paula")
│   └── rTracker/                    # Native macOS SwiftUI dark studio app
│       ├── rTrackerApp.swift        # Multi-tab WindowGroup, menus, resizable 3-column layout
│       ├── TrackerViewModel.swift   # Per-tab state, undo/redo, editing, MIDI & sampler coordination
│       ├── TransportBarView.swift   # Top transport deck, LCD clock, hardware profiles, MIDI & VU
│       ├── StudioDeckView.swift     # Song Order sidebar, Sample Inspector, Audition Piano & Wave Drawer
│       ├── PatternEditorView.swift  # Responsive 64-row grid with 1-to-1 docked Paula oscilloscopes
│       ├── EffectPickerPopover.swift# Searchable interactive ProTracker effect picker & parameter UI
│       ├── InlinePickers.swift      # Inline Sample Picker & 3-Octave Note Piano popovers
│       ├── ComposeToolsPopover.swift# Amiga Echo Generator & Chord/Arpeggio Helper
│       ├── AudioSampler.swift       # CoreAudio device capture, threshold trigger, MON & MIDI Out trigger
│       ├── SynthSamplerPopover.swift# Hardware Synth & Batch Drum-Kit Sampler UI
│       ├── MIDIInputManager.swift   # CoreMIDI keyboard, Mod Wheel, Pitch Bend & CC input
│       ├── MIDIOutputManager.swift  # 24 PPQN MIDI Clock & per-sample hardware synth sequencer
│       ├── MIDISettingsPopover.swift# MIDI Clock & per-sample routing popover
│       ├── KeyHandlerView.swift     # Window-scoped AppKit keyDown monitor
│       └── Theme.swift              # Dark studio palette & typography tokens
└── Tests/
    └── TrackerCoreTests/            # Unit tests for period table, .mod codec, DSP, engine & WAV export
```

---

## License, Support & Feedback

- **License**: Copyright © Robert Gustavsson. rTracker and TrackerCore are licensed under the **[GNU General Public License, version 3 only](LICENSE)** (`GPL-3.0-only`). GitHub releases under this license link to the source used to build the DMG.
- **Support**: rTracker is free forever. If it brings back good Amiga memories or helps you make music, you can **[Buy Me a Beer](https://www.buymeacoffee.com/ragonline)**!
- **Bug Reports**: Bug reports via **GitHub Issues** are welcome! Please note that **pull requests are not being accepted at this time**.
