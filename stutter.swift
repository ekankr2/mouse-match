import CoreGraphics
import Foundation
import IOKit.hid

// usage: stutter [seconds]
// Finds and logs stutters: stretches where the G102 keeps reporting but cursor events stop.

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "600") ?? 600
let gapMs = 15.0

var tb = mach_timebase_info_data_t()
mach_timebase_info(&tb)
func ms(_ t: UInt64) -> Double { Double(t) * Double(tb.numer) / Double(tb.denom) / 1e6 }

var lastEvent: UInt64 = 0
var lastTS = 0.0
var reportsSinceEvent = 0, rawSinceEvent = 0
var totalReports = 0, totalEvents = 0, gaps = 0
var prevTrue: CGPoint?
var gapSizes: [Double] = []
let fmt = DateFormatter()
fmt.dateFormat = "HH:mm:ss.SSS"
setvbuf(stdout, nil, _IOLBF, 0)
pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0)

let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x46D, kIOHIDProductIDKey: 0xC092] as CFDictionary)
IOHIDManagerRegisterInputValueCallback(mgr, { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    guard IOHIDElementGetUsagePage(el) == UInt32(kHIDPage_GenericDesktop) else { return }
    let usage = IOHIDElementGetUsage(el)
    guard usage == UInt32(kHIDUsage_GD_X) || usage == UInt32(kHIDUsage_GD_Y) else { return }
    let v = IOHIDValueGetIntegerValue(value)
    guard v != 0 else { return }
    rawSinceEvent += abs(v)
    if usage == UInt32(kHIDUsage_GD_X) { reportsSinceEvent += 1; totalReports += 1 }
}, nil)
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
guard IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
    print("Input Monitoring permission required")
    exit(1)
}

let mask = [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
    .reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask,
    callback: { _, _, event, _ in
        let now = mach_absolute_time()
        // event.timestamp = when the system created the event (ns). A wide gap between those means the system stalled;
        // a wide gap between creation and arrival here means delivery (an intercepting program) is slow.
        let ts = Double(event.timestamp) / 1e6
        let made = lastTS == 0 ? 0 : ts - lastTS
        let delay = ms(now) - ts
        lastTS = ts
        let cur = CGEvent(source: nil)?.location ?? event.location
        if (made > gapMs && reportsSinceEvent >= 5) || delay > gapMs {
            gaps += 1
            gapSizes.append(max(made, delay))
            let jump = prevTrue.map { "(\(Int(cur.x - $0.x)),\(Int(cur.y - $0.y)))" } ?? "-"
            print("\(fmt.string(from: Date())) event gap \(Int(made))ms | delivery delay \(Int(delay))ms | reports meanwhile \(reportsSinceEvent), \(rawSinceEvent) counts | cursor jump \(jump)")
        }
        lastEvent = now
        reportsSinceEvent = 0
        rawSinceEvent = 0
        totalEvents += 1
        prevTrue = cur
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
else {
    print("Failed to create event tap")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
    print("Done: \(totalReports) reports, \(totalEvents) events, \(gaps) gaps, longest \(Int(gapSizes.max() ?? 0))ms")
    exit(0)
}
print("\(fmt.string(from: Date())) monitoring started (\(Int(seconds)) s)")
RunLoop.main.run()
