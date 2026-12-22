// Prüft assets/quiz/form.js gegen spec/fixtures/superschul.json in Chrome ohne Fenster. Aufruf: node tool/check_quiz_form.mjs [Pfad zu Chrome]
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const chrome = process.argv[2] ?? (process.platform === "win32" ? "C:/Program Files/Google/Chrome/Application/chrome.exe" : "google-chrome");
const root = new URL("..", import.meta.url);
const read = (path) => readFileSync(new URL(path, root), "utf8");
const dir = mkdtempSync(join(tmpdir(), "quiz-"));
try {
  const data = JSON.stringify(JSON.parse(read("spec/fixtures/superschul.json")).quizPage).replaceAll("<", "\\u003c");
  const page = join(dir, "t.html");
  writeFileSync(page, read("assets/quiz/form.test.html").replace('<script src="form.js"></script>', () => `<script>window.FIXTURE=${data}</script><script>${read("assets/quiz/form.js")}</script>`));
  const html = execFileSync(chrome, ["--headless=new", "--disable-gpu", `--user-data-dir=${join(dir, "p")}`, "--dump-dom", pathToFileURL(page).href], { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
  const title = html.match(/<title>([^<]*)/)?.[1];
  console.log(title);
  process.exitCode = title === "ok" ? 0 : 1;
} finally {
  try { rmSync(dir, { recursive: true, force: true, maxRetries: 5 }); } catch { /* Chrome hält die Datei noch kurz */ }
}
