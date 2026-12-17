import AppKit
import CoreGraphics
import IOKit.hid

// 윈도우 "포인터 정확도 향상" 커서 연산을 맥 G102에 그대로 적용.
// 알고리즘 출처: github.com/junaga/windows-pointer-linux (win32kbase.sys 감사 기록, BSD-3)
//   mousematch            상주 실행
//   mousematch --test 20  20초만 돌고 원래대로 (커서가 이상해져도 저절로 풀림)
//   mousematch --replay   stdin "dx dy" 줄을 엔진에 넣어 결과만 출력 (검증용)

let pointerSpeed: Int64 = 10 // 윈도우 포인터 속도 n/20
let displayDpi: Int64 = 120 // 윈도우 화면 배율 100%=96, 125%=120, 150%=144
let vendorID = 0x46D, productID = 0xC092 // G102
let deviceMatch = "{\"VendorID\":\(vendorID),\"ProductID\":\(productID)}"

struct Engine {
    var kx = [Int64](repeating: 0, count: 5)
    var slopes = [Int64](repeating: 0, count: 4)
    var intercepts = [Int64](repeating: 0, count: 4)
    var remX: Int64 = 0, remY: Int64 = 0
    var prev = 0

    init() {
        let xs: [Int64] = [0, 0x6E15, 0x14000, 0x3DC29, 0x280000]
        let ys: [Int64] = [0, 0x111FD, 0x42400, 0x12FC00, 0x1BBC000]
        let dpiFactor = (displayDpi << 16) / 120
        let speedFactor = (pointerSpeed << 16) / 10
        let sy = ys.map { (((dpiFactor * $0) >> 16) * speedFactor) >> 16 }
        kx = xs.map { ($0 * 0x38000) >> 16 }
        for i in 0 ..< 4 {
            slopes[i] = ((sy[i + 1] - sy[i]) << 16) / (kx[i + 1] - kx[i])
            intercepts[i] = sy[i] - ((slopes[i] * kx[i]) >> 16)
        }
    }

    mutating func apply(_ rx: Int64, _ ry: Int64) -> (x: Int64, y: Int64) {
        if rx == 0, ry == 0 { return (0, 0) }
        let xf = rx * 65536, yf = ry * 65536
        let ax = abs(xf), ay = abs(yf)
        let dist = max(ax, ay) + (min(ax, ay) >> 1)
        let seg = (0 ..< 3).first { dist <= kx[$0 + 1] } ?? 3
        var gain = slopes[seg] + (intercepts[seg] << 16) / dist
        if prev < seg {
            gain = (gain + slopes[prev] + (intercepts[prev] << 16) / dist) >> 1
        }
        prev = seg
        let xt = ((xf * gain) >> 16) + remX
        let yt = ((yf * gain) >> 16) + remY
        remX = xt % 65536
        remY = yt % 65536
        return (xt / 65536, yt / 65536)
    }
}

var engine = Engine()
let args = CommandLine.arguments

if args.contains("--replay") {
    while let line = readLine() {
        let p = line.split(separator: " ").compactMap { Int64($0) }
        guard p.count == 2 else { continue }
        let o = engine.apply(p[0], p[1])
        print(o.x, o.y)
    }
    exit(0)
}

let axOK = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
let hidOK = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
guard axOK, hidOK else {
    print("권한 필요: 손쉬운 사용 \(axOK), 입력 모니터링 \(hidOK)")
    exit(1)
}

// macOS 자체 가속을 끄면 이벤트 델타 = 마우스 원시 카운트 (실측 1.000)
func setSystemAcceleration(off: Bool) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
    p.arguments = ["property", "--matching", deviceMatch, "--set", "{\"HIDMouseAcceleration\":\(off ? -65536 : 65536)}"]
    p.standardOutput = FileHandle.nullDevice
    try? p.run()
    p.waitUntilExit()
}

// 이벤트의 델타 필드는 보고와 어긋날 때가 있어서(실측 20%), 원시 HID 보고를 직접 엔진에 넣는다.
// 트랙패드는 건드리지 않도록 G102가 방금 보고했을 때만 변환.
var lastMouseReport: UInt64 = 0
// 시험용 스위치: MM_NOASSOC=1 (워프 뒤 재연결 호출 생략), MM_WARPHZ=250 (워프 빈도 제한)
let noAssoc = ProcessInfo.processInfo.environment["MM_NOASSOC"] != nil
let warpHz = Int(ProcessInfo.processInfo.environment["MM_WARPHZ"] ?? "") ?? 0
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
let windowTicks = UInt64(100_000_000) * UInt64(timebase.denom) / UInt64(timebase.numer)
let warpTicks = warpHz > 0 ? UInt64(1_000_000_000 / warpHz) * UInt64(timebase.denom) / UInt64(timebase.numer) : 0

var repTS: UInt64 = 0, repX: Int64 = 0, repY: Int64 = 0
var rawX: Int64 = 0, rawY: Int64 = 0, outX: Int64 = 0, outY: Int64 = 0
func flushReport() {
    guard repTS != 0 else { return }
    let o = engine.apply(repX, repY)
    rawX += repX; rawY += repY; outX += o.x; outY += o.y
    repTS = 0; repX = 0; repY = 0
}

let hid = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(hid, [kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID] as CFDictionary)
IOHIDManagerRegisterInputValueCallback(hid, { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    guard IOHIDElementGetUsagePage(el) == UInt32(kHIDPage_GenericDesktop) else { return }
    let usage = IOHIDElementGetUsage(el)
    guard usage == UInt32(kHIDUsage_GD_X) || usage == UInt32(kHIDUsage_GD_Y) else { return }
    let ts = IOHIDValueGetTimeStamp(value)
    if ts != repTS { flushReport(); repTS = ts }
    if usage == UInt32(kHIDUsage_GD_X) { repX = Int64(IOHIDValueGetIntegerValue(value)) } else { repY = Int64(IOHIDValueGetIntegerValue(value)) }
    lastMouseReport = mach_absolute_time()
}, nil)
IOHIDManagerRegisterDeviceMatchingCallback(hid, { _, _, _, _ in
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { setSystemAcceleration(off: true) }
}, nil)
IOHIDManagerScheduleWithRunLoop(hid, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
guard IOHIDManagerOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
    print("입력 모니터링 권한 필요")
    exit(1)
}

var displays: [CGRect] = []
func loadDisplays() {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var n: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &n)
    displays = ids.prefix(Int(n)).map { CGDisplayBounds($0) }
}
loadDisplays()
CGDisplayRegisterReconfigurationCallback({ _, _, _ in loadDisplays() }, nil)

func clamp(_ p: CGPoint) -> CGPoint {
    if displays.contains(where: { $0.contains(p) }) { return p }
    return displays.map { CGPoint(x: min(max(p.x, $0.minX), $0.maxX - 1), y: min(max(p.y, $0.minY), $0.maxY - 1)) }
        .min { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) } ?? p
}

// 커서 계산이 다른 앱에 밀리지 않게 화면 조작 등급으로
pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0)
setvbuf(stdout, nil, _IOLBF, 0)
// 워프 뒤 마우스 입력을 잠깐 무시하는 기본 동작(0.25초) 끄기
CGEventSource(stateID: .combinedSessionState)?.localEventsSuppressionInterval = 0

var lastPos: CGPoint?
var lastWarp: UInt64 = 0
var warpPending = false
func warp(_ p: CGPoint, _ now: UInt64) {
    CGWarpMouseCursorPosition(p)
    if !noAssoc { CGAssociateMouseAndMouseCursorPosition(1) }
    lastWarp = now
    warpPending = false
}
var lastEventTime: UInt64 = 0
var tap: CFMachPort?

let mask = [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
    .reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
tap = CGEvent.tapCreate(
    tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
    callback: { _, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            print("\(Date()) 탭 꺼짐(\(type == .tapDisabledByTimeout ? "시간 초과" : "사용자 입력")) → 다시 켬")
            return Unmanaged.passUnretained(event)
        }
        guard mach_absolute_time() - lastMouseReport < windowTicks else {
            lastPos = nil
            rawX = 0; rawY = 0; outX = 0; outY = 0
            return Unmanaged.passUnretained(event)
        }
        flushReport()
        // 시스템이 이벤트에 적어 준 위치는 워프 전에 미리 계산된 것이 섞여 있어 믿을 수 없다(실측 30% 어긋남).
        // 움직이는 동안은 직접 들고 있는 위치만 쓰고, 쉬었다 다시 움직일 때만 진짜 커서에서 다시 잡는다.
        let now = mach_absolute_time()
        if now - lastEventTime > windowTicks { lastPos = nil }
        lastEventTime = now
        var base = lastPos ?? .zero
        if lastPos == nil {
            let cur = CGEvent(source: nil)?.location ?? event.location
            base = CGPoint(x: cur.x - CGFloat(rawX), y: cur.y - CGFloat(rawY))
        }
        let out = (x: outX, y: outY)
        rawX = 0; rawY = 0; outX = 0; outY = 0
        let pos = clamp(CGPoint(x: base.x + CGFloat(out.x), y: base.y + CGFloat(out.y)))
        event.setIntegerValueField(.mouseEventDeltaX, value: out.x)
        event.setIntegerValueField(.mouseEventDeltaY, value: out.y)
        // event.location만 바꾸면 시스템의 실제 커서는 원시 이동량대로 따로 간다(실측). 실제 커서도 옮긴다.
        if warpTicks == 0 || now - lastWarp >= warpTicks {
            warp(pos, now)
        } else if !warpPending {
            // 건너뛴 이벤트의 마지막 위치는 조금 뒤에 한 번 옮겨 준다
            warpPending = true
            DispatchQueue.main.asyncAfter(deadline: .now() + .nanoseconds(1_000_000_000 / warpHz)) {
                if warpPending, let p = lastPos { warp(p, mach_absolute_time()) }
            }
        }
        event.location = pos
        lastPos = pos
        return Unmanaged.passUnretained(event)
    }, userInfo: nil)
guard let tap else {
    print("손쉬운 사용 권한 필요")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)

func quit() -> Never {
    setSystemAcceleration(off: false)
    exit(0)
}
signal(SIGTERM, SIG_IGN)
signal(SIGINT, SIG_IGN)
let sources = [SIGTERM, SIGINT].map { sig -> DispatchSourceSignal in
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { quit() }
    s.resume()
    return s
}
NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
    setSystemAcceleration(off: true)
}
if let i = args.firstIndex(of: "--test"), i + 1 < args.count, let s = Double(args[i + 1]) {
    Timer.scheduledTimer(withTimeInterval: s, repeats: false) { _ in quit() }
}
setSystemAcceleration(off: true)
_ = sources
RunLoop.main.run()
