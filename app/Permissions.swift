import AppKit
import IOKit.hid

/// Shown until both permissions are on. Closes itself then.
final class Permissions: NSObject {
    private var window: NSWindow!
    private var rows: [(granted: () -> Bool, button: NSButton)] = []
    private var timer: Timer?
    private let done: () -> Void

    static var granted: Bool { AXIsProcessTrusted() && listening() }
    private static func listening() -> Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }

    init(done: @escaping () -> Void) {
        self.done = done
        super.init()
        let title = NSTextField(labelWithString: Text.permissions)
        title.font = .systemFont(ofSize: 20, weight: .bold)
        let stack = NSStackView(views: [
            title,
            row(Text.accessibility, Text.accessibilityWhy, { AXIsProcessTrusted() }, #selector(accessibility)),
            row(Text.input, Text.inputWhy, Permissions.listening, #selector(input)),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 28, right: 28)
        for r in stack.arrangedSubviews.dropFirst() { r.widthAnchor.constraint(equalToConstant: 400).isActive = true }
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "MouseMatch"
        window.isReleasedWhenClosed = false
        window.contentView = stack
        window.setContentSize(stack.fittingSize)
        window.center()
        refresh()
        timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func row(_ name: String, _ why: String, _ granted: @escaping () -> Bool, _ action: Selector) -> NSView {
        let label = NSTextField(labelWithString: name)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        let detail = NSTextField(labelWithString: why)
        detail.textColor = .secondaryLabelColor
        let words = NSStackView(views: [label, detail])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = 2
        let button = NSButton(title: Text.open, target: self, action: action)
        rows.append((granted, button))
        let r = NSStackView(views: [words, button])
        r.distribution = .equalSpacing
        return r
    }

    private func refresh() {
        for r in rows {
            let on = r.granted()
            r.button.title = on ? Text.on : Text.open
            r.button.isEnabled = !on
        }
        if Permissions.granted {
            timer?.invalidate()
            window.close()
            done()
        }
    }

    // The request adds the app to the list in System Settings, so only the switch is left to turn on
    @objc private func accessibility() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": false] as CFDictionary)
        reveal("Privacy_Accessibility")
    }

    @objc private func input() {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        reveal("Privacy_ListenEvent")
    }

    private func reveal(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
