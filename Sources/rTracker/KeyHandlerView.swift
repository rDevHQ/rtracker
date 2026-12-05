import SwiftUI
import AppKit

/// Installs a local AppKit keyDown monitor scoped strictly to the owning window/tab,
/// so NoiseTracker/ProTracker keyboard input works immediately and never bleeds between tabs.
struct KeyboardMonitorView: NSViewRepresentable {
    let onKeyDown: (NSEvent) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(onKeyDown: onKeyDown)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.hostView = view
        context.coordinator.startMonitoring()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.hostView = nsView
        context.coordinator.onKeyDown = onKeyDown
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stopMonitoring()
    }

    final class Coordinator {
        weak var hostView: NSView?
        var onKeyDown: (NSEvent) -> Bool
        private var monitor: Any?

        init(onKeyDown: @escaping (NSEvent) -> Bool) {
            self.onKeyDown = onKeyDown
        }

        func startMonitoring() {
            stopMonitoring()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self,
                      let viewWindow = self.hostView?.window,
                      event.window === viewWindow,
                      viewWindow.isKeyWindow else {
                    return event
                }
                return self.onKeyDown(event) ? nil : event
            }
        }

        func stopMonitoring() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        deinit {
            stopMonitoring()
        }
    }
}

/// Syncs `NSWindow.isDocumentEdited` and prompts to save before closing a tab/window with unsaved edits.
struct WindowCloseGuardView: NSViewRepresentable {
    let title: String
    let isDirty: Bool
    let onSave: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(title: title, isDirty: isDirty, onSave: onSave)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        DispatchQueue.main.async {
            if let window = view.window {
                context.coordinator.attach(to: window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.title = title
        context.coordinator.isDirty = isDirty
        context.coordinator.onSave = onSave
        if let window = nsView.window {
            context.coordinator.attach(to: window)
            window.isDocumentEdited = isDirty
        }
    }

    final class Coordinator: NSObject, NSWindowDelegate {
        var title: String
        var isDirty: Bool
        var onSave: () -> Void
        private weak var attachedWindow: NSWindow?

        init(title: String, isDirty: Bool, onSave: @escaping () -> Void) {
            self.title = title
            self.isDirty = isDirty
            self.onSave = onSave
        }

        func attach(to window: NSWindow) {
            guard attachedWindow !== window else { return }
            attachedWindow = window
            window.delegate = self
            window.isDocumentEdited = isDirty
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            guard isDirty else { return true }
            let alert = NSAlert()
            alert.alertStyle = .warning
            let cleanTitle = title.replacingOccurrences(of: " •", with: "")
            alert.messageText = "Save changes to \"\(cleanTitle)\"?"
            alert.informativeText = "Your unsaved tracker edits will be lost if you close this tab without saving."
            alert.addButton(withTitle: "Save .mod")
            alert.addButton(withTitle: "Don't Save")
            alert.addButton(withTitle: "Cancel")

            let response = alert.runModal()
            switch response {
            case .alertFirstButtonReturn:
                onSave()
                return !isDirty
            case .alertSecondButtonReturn:
                return true
            default:
                return false
            }
        }
    }
}
