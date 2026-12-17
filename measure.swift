import CoreGraphics
import Foundation
import IOKit.hid

// usage: swift measure.swift [seconds]
// 마우스 원시 카운트(HID)와 커서가 실제로 움직인 pt를 동시에 세서 pt/count 비율을 낸다.
// 윈도우 6/11 + 포인터 정확도 향상 끔 = 1.000

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "10") ?? 10
let windowMs = 50.0

var rawTotal = 0.0, ptTotal = 0.0, reports = 0, events = 0
var rawWin = 0.0, ptWin = 0.0
var locTotal = 0.0, trueTotal = 0.0
var prevTrue: CGPoint?
var repTS: UInt64 = 0, repX = 0, repY = 0
var dump: [String] = []
var mism: [String] = []
var prevLoc: CGPoint?
var windows: [(raw: Double, pt: Double)] = []

let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x46D, kIOHIDProductIDKey: 0xC092] as CFDictionary) // G102만
IOHIDManagerRegisterInputValueCallback(mgr, { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    guard IOHIDElementGetUsagePage(el) == UInt32(kHIDPage_GenericDesktop) else { return }
    let usage = IOHIDElementGetUsage(el)
    guard usage == UInt32(kHIDUsage_GD_X) || usage == UInt32(kHIDUsage_GD_Y) else { return }
    let ts = IOHIDValueGetTimeStamp(value)
    if ts != repTS { if repTS != 0 { dump.append("\(repX) \(repY)") }; repTS = ts; repX = 0; repY = 0 }
    if usage == UInt32(kHIDUsage_GD_X) { repX = IOHIDValueGetIntegerValue(value) } else { repY = IOHIDValueGetIntegerValue(value) }
    let v = abs(Double(IOHIDValueGetIntegerValue(value)))
    rawTotal += v
    rawWin += v
    if usage == UInt32(kHIDUsage_GD_X) { reports += 1 }
}, nil)
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted {
    print("입력 모니터링 권한 요청 중... (granted: \(IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)))")
}
let openResult = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
guard openResult == kIOReturnSuccess else {
    print("HID 열기 실패 (\(String(openResult, radix: 16))). 시스템 설정 > 개인정보 보호 및 보안 > 입력 모니터링에서 이 터미널을 허용해야 함.")
    exit(1)
}

let mask = [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
    .reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
    eventsOfInterest: mask,
    callback: { _, _, event, _ in
        let d = abs(event.getDoubleValueField(.mouseEventDeltaX)) + abs(event.getDoubleValueField(.mouseEventDeltaY))
        ptTotal += d
        events += 1
        let loc = event.location
        if let t = CGEvent(source: nil)?.location { if let p = prevTrue { trueTotal += abs(t.x - p.x) + abs(t.y - p.y) }; prevTrue = t }
        if let p = prevLoc { locTotal += abs(loc.x - p.x) + abs(loc.y - p.y) }
        if let p = prevLoc, ProcessInfo.processInfo.environment["DBG"] != nil { let ex = event.getIntegerValueField(.mouseEventDeltaX), ey = event.getIntegerValueField(.mouseEventDeltaY); mism.append("d=(\(ex),\(ey)) dloc=(\(loc.x - p.x),\(loc.y - p.y)) loc=(\(loc.x),\(loc.y)) dbl=(\(event.getDoubleValueField(.mouseEventDeltaX)))") }
        prevLoc = loc
        ptWin += d
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
else {
    print("이벤트 탭 생성 실패. 입력 모니터링 권한 필요.")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

Timer.scheduledTimer(withTimeInterval: windowMs / 1000, repeats: true) { _ in
    if rawWin > 0 { windows.append((rawWin, ptWin)) }
    rawWin = 0
    ptWin = 0
}
Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { _ in
    guard rawTotal > 200 else {
        print("움직임 부족 (raw \(Int(rawTotal)) counts). 재는 동안 마우스를 계속 움직여야 함.")
        exit(2)
    }
    print(String(format: "raw %.0f counts, cursor %.0f pt, ratio %.4f pt/count", rawTotal, ptTotal, ptTotal / rawTotal))
    print(String(format: "화면의 진짜 커서 이동 %.0f pt / 이벤트에 적힌 위치 이동 %.0f pt / 이벤트 델타 합 %.0f pt", trueTotal, locTotal, ptTotal))
    if CommandLine.arguments.count > 2 { try? dump.joined(separator: "\n").write(toFile: CommandLine.arguments[2], atomically: true, encoding: .utf8) }
    if !mism.isEmpty { let bad = mism.filter { l in let a = l.components(separatedBy: " dloc=")[0].dropFirst(2), b = l.components(separatedBy: " dloc=")[1].components(separatedBy: " loc=")[0]; return a.replacingOccurrences(of: ",", with: ".0,").replacingOccurrences(of: ")", with: ".0)") != b }; print("불일치 \(bad.count)/\(mism.count)"); bad.prefix(25).forEach { print($0) } }
    print("HID 보고 \(reports)회, 커서 이벤트 \(events)회")
    let peak = windows.map(\.raw).max() ?? 0
    print(String(format: "최대 보고율 약 %.0f Hz", Double(reports) / (Double(windows.count) * windowMs / 1000)))
    // 속도 구간별 비율이 같으면 가속 없음
    let sorted = windows.sorted { $0.raw < $1.raw }
    let n = sorted.count / 3
    if n > 0 {
        for (name, part) in [("느림", sorted[..<n]), ("중간", sorted[n ..< 2 * n]), ("빠름", sorted[(2 * n)...])] {
            let r = part.reduce(0) { $0 + $1.raw }, p = part.reduce(0) { $0 + $1.pt }
            print(String(format: "  %@ (평균 %.0f counts/s): %.4f", name, r / Double(part.count) / (windowMs / 1000), p / r))
        }
    }
    _ = peak
    exit(0)
}
print("\(Int(seconds))초 동안 마우스를 느리게·빠르게 섞어서 움직이기")
RunLoop.main.run()
