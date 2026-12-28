import AppKit

final class App: NSObject, NSApplicationDelegate {
    private var settings = Settings.load()
    private var driver: Driver!
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var permissions: Permissions?
    private var sigterm: DispatchSourceSignal!
    private var activity: NSObjectProtocol!

    func applicationDidFinishLaunching(_: Notification) {
        // Keeps macOS from slowing the app down in the background, which would show as a stuttering cursor
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Moving the cursor")
        signal(SIGTERM, SIG_IGN)
        sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        sigterm.setEventHandler { NSApp.terminate(nil) }
        sigterm.resume()

        driver = Driver(settings)
        popover.behavior = .transient
        popover.contentViewController = Panel(settings, mice: { [driver] in driver!.mice() }) { [self] s in
            settings = s
            driver.update(s)
            drawIcon()
        }
        item.button?.target = self
        item.button?.action = #selector(open)
        drawIcon()
        if Permissions.granted {
            begin()
        } else {
            permissions = Permissions { [self] in
                permissions = nil
                begin()
            }
            permissions?.show()
        }
    }

    private func begin() {
        guard driver.start() else {
            // A permission given while the app is open counts only after it is opened again
            let again = NSWorkspace.OpenConfiguration()
            again.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: again) { _, _ in
                DispatchQueue.main.async { exit(0) }
            }
            return
        }
        started = true
        driver.update(settings)
        let refresh: (Notification) -> Void = { [self] _ in driver.update(settings) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main, using: refresh)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: refresh)
    }

    private var started = false

    func applicationWillTerminate(_: Notification) {
        if started { driver.stop() }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        open()
        return false
    }

    @objc private func open() {
        if let permissions { return permissions.show() }
        guard let button = item.button else { return }
        if popover.isShown { return popover.performClose(nil) }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func drawIcon() {
        let icon = NSImage(systemSymbolName: settings.enabled ? "computermouse.fill" : "computermouse", accessibilityDescription: "MouseMatch")
        icon?.isTemplate = true
        item.button?.image = icon
    }
}

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--replay") {
    // For test.sh: "dx dy" lines in, cursor movement out
    let n = args[(i + 1)...].compactMap { Int($0) }
    var engine = Engine(speed: n[0], precision: n[1] == 1, scale: n[2])
    while let l = readLine() {
        let p = l.split(separator: " ").compactMap { Int64($0) }
        if p.count == 2 {
            let o = engine.apply(p[0], p[1])
            print(o.x, o.y)
        }
    }
    exit(0)
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = App()
app.delegate = delegate
app.run()
