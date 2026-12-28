// The cursor math of Windows. Input: raw counts of one mouse report. Output: Windows pixels.
// Because it works per report, any DPI and polling rate gives the same result as on Windows.
// The "Enhance pointer precision" part is ported from github.com/junaga/windows-pointer-linux (BSD-3).
struct Engine {
    /// Pointer speed multipliers for 1...20 with "Enhance pointer precision" off
    static let plain: [Double] = [
        0.03125, 0.0625, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1,
        1.25, 1.5, 1.75, 2, 2.25, 2.5, 2.75, 3, 3.25, 3.5,
    ]

    private var curve: Curve?
    private var multiplier: Int64
    private var remX: Int64 = 0, remY: Int64 = 0
    private var prev = 0

    /// speed: 1...20, scale: Windows display scaling in percent
    init(speed: Int, precision: Bool, scale: Int) {
        curve = precision ? Curve(speed: Int64(speed), dpi: Int64(scale * 96 / 100)) : nil
        multiplier = Int64(Engine.plain[speed - 1] * 65536)
    }

    mutating func apply(_ rx: Int64, _ ry: Int64) -> (x: Int64, y: Int64) {
        if rx == 0, ry == 0 { return (0, 0) }
        let xf = rx * 65536, yf = ry * 65536
        var gain = multiplier
        if let c = curve {
            let ax = abs(xf), ay = abs(yf)
            let dist = max(ax, ay) + (min(ax, ay) >> 1)
            let seg = (0 ..< 3).first { dist <= c.x[$0 + 1] } ?? 3
            gain = c.gain(seg, dist)
            if prev < seg { gain = (gain + c.gain(prev, dist)) >> 1 }
            prev = seg
        }
        let xt = ((xf * gain) >> 16) + remX
        let yt = ((yf * gain) >> 16) + remY
        remX = xt % 65536
        remY = yt % 65536
        return (xt / 65536, yt / 65536)
    }

    private struct Curve {
        let x: [Int64]
        var slopes: [Int64] = [], intercepts: [Int64] = []

        init(speed: Int64, dpi: Int64) {
            let ys: [Int64] = [0, 0x111FD, 0x42400, 0x12FC00, 0x1BBC000]
            let dpiFactor = (dpi << 16) / 120, speedFactor = (speed << 16) / 10
            let y = ys.map { (((dpiFactor * $0) >> 16) * speedFactor) >> 16 }
            x = [0, 0x6E15, 0x14000, 0x3DC29, 0x280000].map { ($0 * 0x38000) >> 16 }
            for i in 0 ..< 4 {
                slopes.append(((y[i + 1] - y[i]) << 16) / (x[i + 1] - x[i]))
                intercepts.append(y[i] - ((slopes[i] * x[i]) >> 16))
            }
        }

        func gain(_ seg: Int, _ dist: Int64) -> Int64 { slopes[seg] + (intercepts[seg] << 16) / dist }
    }
}
