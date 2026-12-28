import AppKit
import IOKit.hid
import IOKit.hidsystem

/// Reads raw mouse reports, runs them through the Windows math, and puts the cursor there.
/// Lives on its own thread so that nothing in the interface can hold the cursor up.
final class Driver {
    struct Mouse { let name: String; let hz: Int? }

    private var loop: CFRunLoop!
    private var engine: Engine
    private var ratio = 1.0
    private var running = false
    private var tap: CFMachPort?
    private var manager: IOHIDManager!
    private let system = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private let lock = NSLock()
    private var intervals: [IOHIDDevice: [UInt64]] = [:]
    private var names: [IOHIDDevice: String] = [:]

    init(_ s: Settings) {
        engine = Engine(speed: s.speed, precision: s.precision, scale: s.scale)
        ratio = pointsPerPixel()
        mach_timebase_info(&timebase)
    }

    /// False when macOS refuses, which means a permission is missing.
    func start() -> Bool {
        var ok = false
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            loop = CFRunLoopGetCurrent()
            ok = open()
            ready.signal()
            if ok { CFRunLoopRun() }
        }
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return ok
    }

    func update(_ s: Settings) {
        let points = pointsPerPixel()
        perform { [self] in
            engine = Engine(speed: s.speed, precision: s.precision, scale: s.scale)
            ratio = points
            loadDisplays()
            running = s.enabled
            last = nil
            tap.map { CGEvent.tapEnable(tap: $0, enable: running) }
            holdAcceleration()
        }
    }

    /// Gives the mouse back to macOS. Waits, so it is safe to exit afterwards.
    func stop() {
        let done = DispatchSemaphore(value: 0)
        perform { [self] in
            running = false
            tap.map { CGEvent.tapEnable(tap: $0, enable: false) }
            holdAcceleration()
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }

    /// Connected mice with the polling rate seen while moving
    func mice() -> [Mouse] {
        lock.lock()
        defer { lock.unlock() }
        return names.map { device, name in
            guard let seen = intervals[device], seen.count >= 100 else { return Mouse(name: name, hz: nil) }
            let typical = Double(seen.sorted()[seen.count / 10]) * Double(timebase.numer) / Double(timebase.denom)
            let hz = 1e9 / max(typical, 1)
            return Mouse(name: name, hz: [125, 250, 500, 1000, 2000, 4000, 8000].min { abs(log(Double($0) / hz)) < abs(log(Double($1) / hz)) })
        }.sorted { ($0.hz ?? 0, $1.name) > ($1.hz ?? 0, $0.name) }
    }

    private func perform(_ work: @escaping () -> Void) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue, work)
        CFRunLoopWakeUp(loop)
    }

    // MARK: Setup

    private func open() -> Bool {
        let me = Unmanaged.passUnretained(self).toOpaque()
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop, kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse] as CFDictionary)
        // Movement only: many keyboards contain a mouse too, and their keys are none of our business
        IOHIDManagerSetInputValueMatchingMultiple(manager, [kHIDUsage_GD_X, kHIDUsage_GD_Y].map {
            [kIOHIDElementUsagePageKey: kHIDPage_GenericDesktop, kIOHIDElementUsageKey: $0]
        } as CFArray)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { me, _, _, device in
            Unmanaged<Driver>.fromOpaque(me!).takeUnretainedValue().added(device)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { me, _, _, device in
            Unmanaged<Driver>.fromOpaque(me!).takeUnretainedValue().removed(device)
        }, me)
        IOHIDManagerRegisterInputValueCallback(manager, { me, _, _, value in
            Unmanaged<Driver>.fromOpaque(me!).takeUnretainedValue().moved(value)
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, loop, CFRunLoopMode.commonModes.rawValue)
        guard IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return false }

        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: types.reduce(0) { $0 | (1 << CGEventMask($1.rawValue)) },
                                callback: { _, type, event, me in
                                    Unmanaged<Driver>.fromOpaque(me!).takeUnretainedValue().handle(type, event)
                                    return Unmanaged.passUnretained(event)
                                }, userInfo: me)
        guard let tap else { return false }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopAddSource(loop, CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

        // macOS otherwise ignores the mouse for 0.25 s after the cursor is placed
        CGEventSource(stateID: .combinedSessionState)?.localEventsSuppressionInterval = 0
        loadDisplays()

        // Waking up, plugging in, or the tracking speed slider all bring the macOS acceleration back
        CFRunLoopAddTimer(loop, CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 2, 2, 0, 0) { [self] _ in
            if running { holdAcceleration() }
        }, .commonModes)
        return true
    }

    /// Off (-1) means one count moves the cursor exactly one point, which is what `handle` relies on.
    private func holdAcceleration() {
        let own = UserDefaults.standard.object(forKey: "com.apple.mouse.scaling") as? Double ?? 1
        let wanted = running ? -65536 : Int(own * 65536)
        for s in IOHIDEventSystemClientCopyServices(system) as? [IOHIDServiceClient] ?? [] {
            func get(_ key: String) -> Any? { IOHIDServiceClientCopyProperty(s, key as CFString) }
            guard get("HIDPointerAccelerationType") as? String == "HIDMouseAcceleration",
                  get("HIDMouseAcceleration") as? Int != wanted else { continue }
            IOHIDServiceClientSetProperty(s, "HIDMouseAcceleration" as CFString, wanted as CFNumber)
        }
    }

    private var displays: [CGRect] = []
    private func loadDisplays() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &n)
        displays = ids.prefix(Int(n)).map(CGDisplayBounds)
    }

    private func added(_ d: IOHIDDevice) {
        func get(_ key: String) -> Any? { IOHIDDeviceGetProperty(d, key as CFString) }
        let apple = [0x05AC, 0x004C].contains(get(kIOHIDVendorIDKey) as? Int ?? 0)
        let trackpad = apple && [0x030E, 0x0265, 0x0324].contains(get(kIOHIDProductIDKey) as? Int ?? 0)
        guard get("Built-In") as? Int != 1, !trackpad else { return }
        lock.lock()
        names[d] = get(kIOHIDProductKey) as? String ?? "Mouse"
        lock.unlock()
    }

    private func removed(_ d: IOHIDDevice) {
        lock.lock()
        names[d] = nil
        intervals[d] = nil
        lock.unlock()
    }

    // MARK: Reports

    private var timebase = mach_timebase_info_data_t()
    private var report: (device: IOHIDDevice, time: UInt64, x: Int64, y: Int64)?
    private var lastReport: UInt64 = 0
    private var raw = (x: Int64(0), y: Int64(0)), out = (x: Int64(0), y: Int64(0))

    // Movement comes from the reports and not from the events: about 20% of event deltas disagree with
    // the reports, and some merge two reports, which changes what the Windows math returns.
    private func moved(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let device = IOHIDElementGetDevice(element)
        guard running, names[device] != nil, IOHIDElementIsRelative(element) else { return }
        let time = IOHIDValueGetTimeStamp(value)
        if report?.time != time || report?.device != device {
            flush()
            if let before = lastTimes[device], time > before { note(device, time - before) }
            lastTimes[device] = time
            report = (device, time, 0, 0)
        }
        let v = Int64(IOHIDValueGetIntegerValue(value))
        if IOHIDElementGetUsage(element) == UInt32(kHIDUsage_GD_X) { report!.x = v } else { report!.y = v }
        lastReport = mach_absolute_time()
    }

    private func flush() {
        guard let r = report else { return }
        let o = engine.apply(r.x, r.y)
        raw.x += r.x; raw.y += r.y
        out.x += o.x; out.y += o.y
        report = nil
    }

    private var lastTimes: [IOHIDDevice: UInt64] = [:]
    private func note(_ d: IOHIDDevice, _ interval: UInt64) {
        guard interval < pause else { return }
        lock.lock()
        intervals[d, default: []].append(interval)
        if intervals[d]!.count > 400 { intervals[d]!.removeFirst(200) }
        lock.unlock()
    }

    // MARK: Events

    private lazy var pause = ticks(100)
    private func ticks(_ ms: Double) -> UInt64 { UInt64(ms * 1e6 * Double(timebase.denom) / Double(timebase.numer)) }

    private var last: CGPoint?
    private var lastEvent: UInt64 = 0
    private var rest = CGPoint.zero

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if running, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        let now = mach_absolute_time()
        // No recent report means the event is from a trackpad or another program
        guard now - min(now, lastReport) < pause else {
            last = nil
            raw = (0, 0); out = (0, 0)
            return
        }
        flush()
        // While moving, trust only our own position: 30% of event positions were computed before the last warp
        if now - lastEvent > pause { last = nil }
        lastEvent = now
        var from = last ?? .zero
        if last == nil {
            let current = CGEvent(source: nil)?.location ?? event.location
            from = CGPoint(x: current.x - CGFloat(raw.x), y: current.y - CGFloat(raw.y))
            rest = .zero
        }
        let dx = Double(out.x) * ratio, dy = Double(out.y) * ratio
        raw = (0, 0); out = (0, 0)
        let to = clamp(CGPoint(x: from.x + dx, y: from.y + dy))
        last = to
        rest.x += dx; rest.y += dy
        let whole = CGPoint(x: rest.x.rounded(.towardZero), y: rest.y.rounded(.towardZero))
        rest.x -= whole.x; rest.y -= whole.y
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(whole.x))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(whole.y))
        event.location = to
        // The event only tells programs where the cursor is. The cursor itself has already moved by the raw counts.
        CGWarpMouseCursorPosition(to)
    }

    private func clamp(_ p: CGPoint) -> CGPoint {
        if displays.contains(where: { $0.contains(p) }) { return p }
        return displays.map { CGPoint(x: min(max(p.x, $0.minX), $0.maxX - 1), y: min(max(p.y, $0.minY), $0.maxY - 1)) }
            .min { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) } ?? p
    }
}
