// app/Engine.swift와 같은 계산. 고치면 `bun test`로 앱과 대조한다.
const PLAIN = [0.03125, 0.0625, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 2.75, 3, 3.25, 3.5];
const X = [0, 0x6e15, 0x14000, 0x3dc29, 0x280000].map((v) => shift(v * 0x38000));

function shift(v: number) { return Math.floor(v / 65536); }

export function engine(speed: number, precision: boolean, scale: number) {
  const dpi = Math.trunc((Math.trunc((scale * 96) / 100) * 65536) / 120);
  const factor = Math.trunc((speed * 65536) / 10);
  const y = [0, 0x111fd, 0x42400, 0x12fc00, 0x1bbc000].map((v) => shift(shift(dpi * v) * factor));
  const slope = [0, 1, 2, 3].map((i) => Math.trunc(((y[i + 1] - y[i]) * 65536) / (X[i + 1] - X[i])));
  const base = slope.map((s, i) => y[i] - shift(s * X[i]));
  const gainAt = (i: number, d: number) => slope[i] + Math.trunc((base[i] * 65536) / d);
  let restX = 0, restY = 0, before = 0;
  return (rx: number, ry: number): [number, number] => {
    if (!rx && !ry) return [0, 0];
    const xf = rx * 65536, yf = ry * 65536;
    let gain = PLAIN[speed - 1] * 65536;
    if (precision) {
      const ax = Math.abs(xf), ay = Math.abs(yf);
      const d = Math.max(ax, ay) + Math.floor(Math.min(ax, ay) / 2);
      const i = [0, 1, 2].find((k) => d <= X[k + 1]) ?? 3;
      gain = gainAt(i, d);
      if (before < i) gain = Math.floor((gain + gainAt(before, d)) / 2);
      before = i;
    }
    const xt = shift(xf * gain) + restX, yt = shift(yf * gain) + restY;
    restX = xt % 65536;
    restY = yt % 65536;
    return [Math.trunc(xt / 65536), Math.trunc(yt / 65536)];
  };
}
