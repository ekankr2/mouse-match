import { defineConfig } from "astro/config";
import { copyFile } from "node:fs/promises";
import bakeFonts from "./src/fonts.mjs";

// eklab.kr/software/mouse-match/ 아래에 붙는다. eklab 사이트는 다른 저장소의 다른 Worker이고, 경로 라우트가 그보다 먼저 받는다.
export default defineConfig({
  site: "https://eklab.kr",
  base: "/software/mouse-match",
  outDir: "./dist/software/mouse-match",
  trailingSlash: "always",
  build: { inlineStylesheets: "always" },
  integrations: [
    bakeFonts(),
    { name: "headers", hooks: { "astro:build:done": () => Promise.all([copyFile("_headers", "dist/_headers")]) } },
  ],
});
