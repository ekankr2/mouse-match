import { LANGS, SITE } from "../text";

const alt = LANGS.map((l) => `<xhtml:link rel="alternate" hreflang="${l.lang}" href="${SITE}${l.path}"/>`).join("");
export const GET = () =>
  new Response(
    `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">${LANGS.map((l) => `<url><loc>${SITE}${l.path}</loc>${alt}</url>`).join("")}</urlset>\n`,
  );
