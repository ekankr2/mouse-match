import CoreGraphics
import Foundation
import IOKit.hid

// usage: stutter [seconds]
// G102는 계속 보고하는데 커서 이벤트가 끊긴 구간(버벅임)을 찾아 기록한다.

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
    print("입력 모니터링 권한 필요")
    exit(1)
}

let mask = [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
    .reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly, eventsOfInterest: mask,
    callback: { _, _, event, _ in
        let now = mach_absolute_time()
        // event.timestamp = 시스템이 이벤트를 만든 시각(ns). 그 간격이 벌어지면 시스템 쪽 끊김,
        // 만든 시각과 여기 도착한 시각이 벌어지면 전달(가로채기 프로그램) 쪽 지연.
        let ts = Double(event.timestamp) / 1e6
        let made = lastTS == 0 ? 0 : ts - lastTS
        let delay = ms(now) - ts
        lastTS = ts
        let cur = CGEvent(source: nil)?.location ?? event.location
        if (made > gapMs && reportsSinceEvent >= 5) || delay > gapMs {
            gaps += 1
            gapSizes.append(max(made, delay))
            let jump = prevTrue.map { "(\(Int(cur.x - $0.x)),\(Int(cur.y - $0.y)))" } ?? "-"
            print("\(fmt.string(from: Date())) 생성 간격 \(Int(made))ms | 전달 지연 \(Int(delay))ms | 그동안 보고 \(reportsSinceEvent)회 \(rawSinceEvent)counts | 커서 점프 \(jump)")
        }
        lastEvent = now
        reportsSinceEvent = 0
        rawSinceEvent = 0
        totalEvents += 1
        prevTrue = cur
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
else {
    print("이벤트 탭 생성 실패")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
    print("끝: 보고 \(totalReports)회, 이벤트 \(totalEvents)회, 끊김 \(gaps)회, 최대 \(Int(gapSizes.max() ?? 0))ms")
    exit(0)
}
print("\(fmt.string(from: Date())) 감시 시작 (\(Int(seconds))초)")
RunLoop.main.run()
