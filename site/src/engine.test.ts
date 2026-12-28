import { expect, test } from "bun:test";
import { engine } from "./engine";

const reports = Array.from({ length: 50000 }, (_, i) => {
  const s = [1, 2, 4, 10, 40, 127, 900][i % 7];
  return [0, 1].map(() => Math.round((Math.random() * 2 - 1) * s));
});
for (const [speed, precision, scale] of [[10, 1, 125], [6, 1, 100], [14, 1, 150], [20, 1, 200], [1, 1, 175], [10, 0, 100], [13, 0, 100]]) {
  test(`speed ${speed}, precision ${precision}, scale ${scale}`, () => {
    const app = Bun.spawnSync(["../build/MouseMatch.app/Contents/MacOS/MouseMatch", "--replay", `${speed}`, `${precision}`, `${scale}`], { stdin: Buffer.from(reports.map((r) => r.join(" ")).join("\n") + "\n") });
    const run = engine(speed, !!precision, scale);
    expect(reports.map(([x, y]) => run(x, y).map((v) => v + 0).join(" ")).join("\n")).toBe(app.stdout.toString().trim());
  });
}
