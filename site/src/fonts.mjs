import { readdir, readFile, writeFile, mkdir } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import path from "node:path";
import subsetFont from "subset-font";

// 빌드된 HTML에 실제로 쓰인 글자만 담아 한 장으로 굽는다.
async function htmlFiles(dir) {
  const all = await readdir(dir, { recursive: true });
  return all.filter((f) => f.endsWith(".html")).map((f) => path.join(dir, f));
}

export default function bakeFonts() {
  return {
    name: "fonts",
    hooks: {
      "astro:build:done": async ({ dir, logger }) => {
        const root = fileURLToPath(dir);
        let text = "";
        for (let i = 32; i < 127; i++) text += String.fromCharCode(i);
        for (const f of await htmlFiles(root)) {
          text += (await readFile(f, "utf8")).replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)));
        }
        const out = await subsetFont(await readFile("src/assets/fonts/AstaSans.woff2"), [...new Set(text)].join(""), {
          targetFormat: "woff2",
          variationAxes: { wght: { min: 400, max: 800 } },
        });
        await mkdir(path.join(root, "fonts"), { recursive: true });
        await writeFile(path.join(root, "fonts/asta.woff2"), out);
        logger.info(`asta.woff2 ${(out.length / 1024).toFixed(0)}KB`);
      },
    },
  };
}
