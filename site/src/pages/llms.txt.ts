import { DOWNLOAD, en, ko, REPO, sentences, SITE } from "../text";

const qa = (list: string[][]) => list.map(([q, a]) => `### ${q}\n${sentences(a)}`).join("\n\n");

export const GET = () =>
  new Response(`# MouseMatch

> ${en.description}

- Download: ${DOWNLOAD}
- Source code: ${REPO}
- Pages: ${SITE}/ (Korean), ${SITE}/en/ (English), ${SITE}/zh/ (Chinese)
- Runs on macOS 13 or later, Apple silicon and Intel

## Why a mouse feels different on a Mac
${qa(en.why)}

## Setup
${en.steps.map(([h, p], i) => `${i + 1}. ${h}. ${p}`).join("\n")}

## Questions
${qa(en.faq)}

## 자주 묻는 질문
${qa(ko.faq)}
`, { headers: { "content-type": "text/plain; charset=utf-8" } });
