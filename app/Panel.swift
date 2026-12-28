import AppKit
import ServiceManagement

/// What opens from the menu bar
final class Panel: NSViewController {
    private var settings: Settings
    private let changed: (Settings) -> Void
    private let mice: () -> [Driver.Mouse]

    private let power = NSSwitch()
    private let mouse = NSTextField(wrappingLabelWithString: "")
    private let number = NSTextField(labelWithString: "")
    private let speed = NSSlider(value: 10, minValue: 1, maxValue: 20, target: nil, action: nil)
    private let precision = NSButton(checkboxWithTitle: Text.precision, target: nil, action: nil)
    private let scale = NSPopUpButton()
    private let login = NSButton(checkboxWithTitle: Text.login, target: nil, action: nil)
    private var timer: Timer?

    init(_ s: Settings, mice: @escaping () -> [Driver.Mouse], changed: @escaping (Settings) -> Void) {
        settings = s
        self.mice = mice
        self.changed = changed
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let title = NSTextField(labelWithString: "MouseMatch")
        title.font = .systemFont(ofSize: 17, weight: .bold)
        mouse.font = .systemFont(ofSize: 12)
        mouse.textColor = .secondaryLabelColor
        mouse.preferredMaxLayoutWidth = 220
        number.font = .monospacedDigitSystemFont(ofSize: 20, weight: .semibold)
        speed.numberOfTickMarks = 20
        speed.allowsTickMarkValuesOnly = true
        speed.setAccessibilityLabel(Text.speed)
        scale.addItems(withTitles: Settings.scales.map { "\($0)%" })
        scale.setAccessibilityLabel(Text.scale)
        power.setAccessibilityLabel("MouseMatch")
        let copy = NSTextField(wrappingLabelWithString: Text.copy)
        copy.font = .systemFont(ofSize: 12)
        copy.textColor = .secondaryLabelColor
        let quit = NSButton(title: Text.quit, target: NSApp, action: #selector(NSApplication.terminate))

        for c in [power, speed, precision, scale] as [NSControl] {
            c.target = self
            c.action = #selector(edit)
        }
        login.target = self
        login.action = #selector(toggleLogin)

        let head = NSStackView(views: [title, mouse])
        head.orientation = .vertical
        head.alignment = .leading
        head.spacing = 2
        let stack = NSStackView(views: [
            row(head, power), line(),
            row(NSTextField(labelWithString: Text.speed), number), speed,
            precision, row(NSTextField(labelWithString: Text.scale), scale), copy, line(),
            row(login, quit),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(4, after: stack.arrangedSubviews[2])
        for v in stack.arrangedSubviews { v.widthAnchor.constraint(equalToConstant: 284).isActive = true }
        view = NSView()
        view.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
        ])
        show()
    }

    override func viewWillAppear() {
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        refreshMice()
        timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refreshMice() }
    }

    override func viewDidDisappear() { timer?.invalidate() }

    private func row(_ a: NSView, _ b: NSView) -> NSView {
        let r = NSStackView(views: [a, b])
        r.distribution = .equalSpacing
        a.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return r
    }

    private func line() -> NSView {
        let b = NSBox()
        b.boxType = .separator
        return b
    }

    private func show() {
        power.state = settings.enabled ? .on : .off
        speed.integerValue = settings.speed
        number.stringValue = "\(settings.speed)"
        precision.state = settings.precision ? .on : .off
        scale.selectItem(at: Settings.scales.firstIndex(of: settings.scale) ?? 0)
        // Windows scales the movement only through its precision curve
        scale.isEnabled = settings.enabled && settings.precision
        for c in [speed, precision] as [NSControl] { c.isEnabled = settings.enabled }
        number.textColor = settings.enabled ? .labelColor : .disabledControlTextColor
    }

    private func refreshMice() {
        let list = mice().map { m in m.hz.map { "\(m.name)\n\(Text.rate) \($0)Hz" } ?? m.name }
        mouse.stringValue = list.isEmpty ? Text.noMouse : list.joined(separator: "\n")
    }

    @objc private func edit() {
        settings.enabled = power.state == .on
        settings.speed = speed.integerValue
        settings.precision = precision.state == .on
        settings.scale = Settings.scales[scale.indexOfSelectedItem]
        settings.save()
        show()
        changed(settings)
    }

    @objc private func toggleLogin() {
        try? login.state == .on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
