import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TrackerCore

private struct TrackerViewModelFocusedKey: FocusedValueKey {
    typealias Value = TrackerViewModel
}

extension FocusedValues {
    var trackerViewModel: TrackerViewModel? {
        get { self[TrackerViewModelFocusedKey.self] }
        set { self[TrackerViewModelFocusedKey.self] = newValue }
    }
}

@main
struct rTrackerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @FocusedValue(\.trackerViewModel) private var activeVM
    @Environment(\.openWindow) private var openWindow
    @AppStorage("showMenuBarPlayer") private var showMenuBarPlayer: Bool = true
    @StateObject private var trackerRegistry = ActiveTrackerRegistry.shared

    var body: some Scene {
        WindowGroup("rTracker") {
            TrackerWindowView()
                .preferredColorScheme(.dark)
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 1440, height: 860)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About rTracker") {
                    openWindow(id: "about")
                }
            }

            CommandGroup(after: .newItem) {
                Button("Reset to New 4-Channel Module") { activeVM?.newModule(channels: 4) }
                Button("Reset to New 8-Channel Module") { activeVM?.newModule(channels: 8) }
                Divider()
                Button("Open Module (.mod / .med / .xm / .s3m)...") { activeVM?.openModPanel() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Load Built-in Demo (Midnight Paula)") { activeVM?.loadDemoModule() }
                Divider()
                Button("Save .mod") { activeVM?.saveMod() }
                    .keyboardShortcut("s", modifiers: .command)
                Button("Save .mod As...") { activeVM?.saveModAsPanel() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button("Export Stereo WAV...") { activeVM?.exportStereoWAVPanel() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Export Per-Channel WAV Stems...") { activeVM?.exportChannelStemsPanel() }
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { activeVM?.undo() }
                    .keyboardShortcut("z", modifiers: .command)
                Button("Redo") { activeVM?.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }

            CommandGroup(replacing: .pasteboard) {
                Button("Copy Channel") { activeVM?.copyCurrentChannel() }
                    .keyboardShortcut("c", modifiers: .command)
                Button("Paste Channel") { activeVM?.pasteIntoCurrentChannel() }
                    .keyboardShortcut("v", modifiers: .command)
                Divider()
                Button("Copy Pattern") { activeVM?.copyCurrentPattern() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                Button("Paste Pattern") { activeVM?.pasteIntoCurrentPattern() }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                Divider()
                Button("Transpose Channel +1 Semitone") { activeVM?.transposeChannel(semitones: 1) }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Transpose Channel -1 Semitone") { activeVM?.transposeChannel(semitones: -1) }
                    .keyboardShortcut("-", modifiers: .command)
                Divider()
                Button("Interpolate Selection") { activeVM?.interpolateSelection() }
                    .keyboardShortcut("i", modifiers: .command)
            }

            CommandMenu("Transport") {
                Button(activeVM?.isPlaying == true ? "Stop" : "Play Song") { activeVM?.togglePlaySong() }
                Button("Loop Current Pattern") { activeVM?.playPattern() }
                Divider()
                Button(activeVM?.isEditMode == true ? "Exit Edit Mode" : "Enter Edit Mode") { activeVM?.toggleEditMode() }
                Divider()
                Button("Tracker Mode") {
                    activeVM?.workspaceMode = .tracker
                    if activeVM?.isToolbarMode == true { activeVM?.toggleToolbarMode() }
                }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Song Library Mode") {
                    activeVM?.workspaceMode = .library
                    if activeVM?.isToolbarMode == true { activeVM?.toggleToolbarMode() }
                }
                    .keyboardShortcut("2", modifiers: .command)
                Button(activeVM?.isToolbarMode == true ? "Exit Toolbar Mode" : "Toolbar Mode") {
                    activeVM?.toggleToolbarMode()
                }
                    .keyboardShortcut("3", modifiers: .command)
                Button(activeVM?.isToolbarPinned == true ? "Unpin Toolbar from Top" : "Pin Toolbar Always on Top") {
                    activeVM?.toggleToolbarPinned()
                }
                    .disabled(activeVM?.isToolbarMode != true)
                Divider()
                Toggle("Show in macOS Menu Bar", isOn: $showMenuBarPlayer)
                Button("Hide / Show Main Window") {
                    trackerRegistry.toggleMainWindowVisibility()
                }
                    .disabled(!showMenuBarPlayer)
                Divider()
                Button("Toggle Amiga LED Filter") { activeVM?.ledFilterEnabled.toggle() }
                    .keyboardShortcut("l", modifiers: .command)
                Button("Unmute All Channels") { activeVM?.unmuteAll() }
            }

            CommandGroup(replacing: .help) {
                Button("rTracker Help") {
                    openWindow(id: "help")
                }
                .keyboardShortcut("?", modifiers: .command)
                Divider()
                Button("GitHub Repository...") {
                    if let url = URL(string: "https://github.com/rDevHQ/rtracker") {
                        NSWorkspace.shared.open(url)
                    }
                }
                Button("Buy Me a Beer (Support rTracker)...") {
                    if let url = URL(string: "https://www.buymeacoffee.com/ragonline") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }

        Window("About rTracker", id: "about") {
            AboutView()
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentSize)

        Window("rTracker Help", id: "help") {
            HelpView()
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 780, height: 600)

        MenuBarExtra(isInserted: $showMenuBarPlayer) {
            MenuBarPlayerPopover(registry: trackerRegistry)
        } label: {
            MenuBarLabelView(registry: trackerRegistry)
        }
        .menuBarExtraStyle(.window)
    }
}

extension Notification.Name {
    static let rTrackerOpenModuleURL = Notification.Name("rTrackerOpenModuleURL")
}

/// Each macOS window or tab owns its own independent TrackerViewModel & audio engine.
struct TrackerWindowView: View {
    @StateObject private var vm = TrackerViewModel()

    var body: some View {
        ContentView(vm: vm)
            .navigationTitle(vm.windowTitle)
            .focusedSceneValue(\.trackerViewModel, vm)
            .onOpenURL { url in
                vm.openMod(from: url)
            }
            .onReceive(NotificationCenter.default.publisher(for: .rTrackerOpenModuleURL)) { note in
                guard let url = note.object as? URL else { return }
                // Open in the key window (or first window if just launched from Finder)
                if NSApp.keyWindow?.title == vm.windowTitle || NSApp.windows.count <= 1 {
                    vm.openMod(from: url)
                }
            }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSWindow.allowsAutomaticWindowTabbing = true
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NotificationCenter.default.post(name: .rTrackerOpenModuleURL, object: first)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

struct ContentView: View {
    @ObservedObject var vm: TrackerViewModel
    @State private var isDropTargeted = false

    @AppStorage("orderColumnWidth") private var orderColumnWidth: Double = 220
    @AppStorage("sampleColumnWidth") private var sampleColumnWidth: Double = 380

    private let minOrderWidth: CGFloat = 160
    private let maxOrderWidth: CGFloat = 420
    private let minSampleWidth: CGFloat = 260
    private let maxSampleWidth: CGFloat = 680
    private let minCenterWidth: CGFloat = 420

    var body: some View {
        Group {
            if vm.isToolbarMode {
                ToolbarPlayerView(vm: vm)
                    .frame(
                        minWidth: ToolbarPlayerView.minContentWidth,
                        minHeight: ToolbarPlayerView.contentHeight,
                        maxHeight: ToolbarPlayerView.contentHeight
                    )
            } else {
                VStack(spacing: 0) {
                    TransportBarView(vm: vm)

                    if vm.workspaceMode == .library {
                        LibraryView(vm: vm, library: SongLibraryManager.shared)
                    } else {
                        // Full-height 3-Column Widescreen Studio Workspace with Draggable Resizers:
                        // [Song Order] | [Pattern Editor + Docked Per-Channel Paula Scopes] | [Sample Inspector + 31-Sample Bank]
                        GeometryReader { geo in
                            let totalW = max(840, geo.size.width - 20) // minus outer padding
                            let clampedOrderW = min(maxOrderWidth, max(minOrderWidth, CGFloat(orderColumnWidth)))
                            let clampedSampleW = min(
                                maxSampleWidth,
                                max(minSampleWidth, min(CGFloat(sampleColumnWidth), totalW - clampedOrderW - minCenterWidth - 20))
                            )

                            HStack(spacing: 0) {
                                OrderSequencerSidebar(vm: vm)
                                    .frame(width: clampedOrderW)

                                ColumnResizeHandle(
                                    onDrag: { delta in
                                        let maxAllowed = min(maxOrderWidth, totalW - clampedSampleW - minCenterWidth - 20)
                                        let next = min(maxAllowed, max(minOrderWidth, clampedOrderW + delta))
                                        orderColumnWidth = Double(next)
                                    },
                                    onReset: {
                                        orderColumnWidth = 220
                                    }
                                )

                                PatternEditorView(vm: vm)
                                    .frame(minWidth: minCenterWidth, maxWidth: .infinity)

                                ColumnResizeHandle(
                                    onDrag: { delta in
                                        let maxAllowed = min(maxSampleWidth, totalW - clampedOrderW - minCenterWidth - 20)
                                        let next = min(maxAllowed, max(minSampleWidth, clampedSampleW - delta))
                                        sampleColumnWidth = Double(next)
                                    },
                                    onReset: {
                                        sampleColumnWidth = 380
                                    }
                                )

                                SampleBankSidebar(vm: vm)
                                    .frame(width: clampedSampleW)
                            }
                            .padding(10)
                        }
                        .background(StudioTheme.windowBg)
                    }

                    StatusBarView(vm: vm)
                }
                .frame(minWidth: 1120, minHeight: 700)
            }
        }
        .background(StudioTheme.windowBg)
        .background(
            KeyboardMonitorView { event in
                vm.handleKeyDown(event)
            }
            .frame(width: 0, height: 0)
        )
        .background(
            WindowCloseGuardView(
                title: vm.windowTitle,
                isDirty: vm.hasUnsavedChanges,
                onSave: { vm.saveMod() }
            )
            .frame(width: 0, height: 0)
        )
        .background(
            WindowModeControllerView(
                isToolbarMode: vm.isToolbarMode,
                isPinned: vm.isToolbarPinned
            )
            .frame(width: 0, height: 0)
        )
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: vm.isToolbarMode ? 6 : 10)
                    .stroke(StudioTheme.cyan, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background(StudioTheme.cyan.opacity(0.08))
                    .overlay(
                        Text(vm.isToolbarMode ? "Drop module to play" : "Drop Amiga .mod file to open in this tab")
                            .font(.system(size: vm.isToolbarMode ? 12.5 : 16, weight: .bold, design: .monospaced))
                            .foregroundStyle(StudioTheme.cyan)
                            .padding(.horizontal, vm.isToolbarMode ? 12 : 18)
                            .padding(.vertical, vm.isToolbarMode ? 6 : 10)
                            .background(StudioTheme.panelBg.opacity(0.95))
                            .cornerRadius(8)
                    )
                    .padding(vm.isToolbarMode ? 4 : 10)
            }
        }
        .onAppear {
            // Prevent the top Song Title TextField from auto-grabbing keyboard focus on launch
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                vm.resignTextFieldFocus()
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    vm.openMod(from: url)
                }
            }
            return true
        }
    }
}

private struct StatusBarView: View {
    @ObservedObject var vm: TrackerViewModel

    var body: some View {
        HStack(spacing: 12) {
            // Contextual Effect Hint
            HStack(spacing: 6) {
                Text("FX")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(StudioTheme.emerald)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(StudioTheme.emerald.opacity(0.14))
                    .cornerRadius(3)
                Text(vm.effectHintText)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(StudioTheme.textPrimary)
                    .lineLimit(1)
            }

            Divider().frame(height: 12).overlay(StudioTheme.border)

            Text(vm.statusMessage)
                .font(.system(size: 11, weight: .regular, design: .monospaced))
                .foregroundStyle(StudioTheme.textSecondary)
                .lineLimit(1)

            Spacer()

            Text("SPACE Play  ·  ESC Edit  ·  TAB Next Ch  ·  Z..M / Q..P Piano  ·  [ ] Oct")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(StudioTheme.textMuted)

            Divider().frame(height: 12).overlay(StudioTheme.border)

            if !vm.connectedMIDIDevices.isEmpty {
                HStack(spacing: 4) {
                    Circle()
                        .fill(StudioTheme.emerald)
                        .frame(width: 6, height: 6)
                    Text("MIDI: \(vm.connectedMIDIDevices.first ?? "Connected")")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(StudioTheme.emerald)
                        .lineLimit(1)
                }
                Divider().frame(height: 12).overlay(StudioTheme.border)
            }

            Text("\(vm.module.formatTag.rawValue) · \(vm.module.channelCount)CH · \(vm.module.patterns.count) PAT")
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(StudioTheme.cyan)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(StudioTheme.panelBg)
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundStyle(StudioTheme.border),
            alignment: .top
        )
    }
}

/// Sleek draggable column divider with resize cursor, hover highlight, and double-click to reset.
private struct ColumnResizeHandle: View {
    let onDrag: (CGFloat) -> Void
    let onReset: () -> Void

    @State private var isHovering = false
    @State private var isDragging = false
    @State private var lastTranslation: CGFloat = 0

    var body: some View {
        ZStack {
            Color.clear
            RoundedRectangle(cornerRadius: 1.5)
                .fill(isDragging ? StudioTheme.cyan : (isHovering ? StudioTheme.cyan.opacity(0.65) : Color.white.opacity(0.08)))
                .frame(width: isDragging || isHovering ? 3 : 1.5, height: isDragging || isHovering ? 64 : 36)
                .animation(.easeOut(duration: 0.12), value: isHovering)
                .animation(.easeOut(duration: 0.12), value: isDragging)
        }
        .frame(width: 10)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
        .onTapGesture(count: 2) {
            onReset()
        }
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { value in
                    isDragging = true
                    let delta = value.translation.width - lastTranslation
                    lastTranslation = value.translation.width
                    onDrag(delta)
                }
                .onEnded { _ in
                    isDragging = false
                    lastTranslation = 0
                }
        )
        .help("Drag to resize column (double-click to reset)")
    }
}
