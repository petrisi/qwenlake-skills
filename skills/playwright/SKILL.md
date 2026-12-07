---
name: playwright
description: Test and automate web pages and web apps in a real browser with Playwright - look at and try a page step by step (playwright cli), automate flows (forms, logins, uploads), write and debug end-to-end tests (@playwright/test, TypeScript first, Python equivalents), accessibility-tree and screenshot snapshots, traces, network mocking, page screenshots and PDFs. Not for native desktop apps (desktop-ui-automation), terminal apps (tui-testing), desktop screenshots (screen-capture), or reading page text for research (web-search).
compatibility: Node.js 20+ (or Python 3.10+); Playwright downloads its own browsers (~130 MB Chromium download).
metadata:
  platforms: linux, windows
  requires-bins: npx|python3
  verified-linux: "2026-12-06"
  verified-windows: "2026-12-07"
  tags: playwright, e2e, end-to-end test, browser automation, web testing, web app, locator, getbyrole, toHaveScreenshot, visual regression, aria snapshot, trace viewer, codegen, playwright cli, headless chromium, form, login, storageState, network mock, page.route, test agents
  sources: "Playwright 1.65.2 (npm) / 1.65.3 (PyPI) release notes 1.62-1.65 and docs; behaviour tested 2026-12-06 on Ubuntu 26.04 and in mcr.microsoft.com/playwright:v1.65.2-noble; Windows 11 23H2 desktop session with Node 26 and Playwright 1.65.2 tested 2026-12-07 (incl. failed-logon measurements)"
---

# Playwright

## 1. Pick the mode

| Need | Use |
|---|---|
| Look at or try something in a page, step by step | **`npx playwright cli`** — a browser session: `snapshot` gives element refs, then `click e9`, `fill e6 "…"`, `screenshot` |
| A one-off check, screenshot or PDF from a script | a short Node or Python script (`chromium.launch()`, section 6) |
| Tests that live in the project | **`@playwright/test`**: specs, `playwright.config.ts`, reports, traces |
| Turn an exploration into a test | `playwright cli` `recording-start` … `recording-stop` (prints code), or `npx playwright codegen URL`; then clean it up |

## 2. Setup

```sh
npm i -D @playwright/test                 # in the project; match the version in package.json/lock
npx playwright install chromium           # browsers go to ~/.cache/ms-playwright (per user, shared)
npx playwright --version
```

- Use Playwright's own browsers: they match the Playwright version and avoid snap/Flatpak
  confinement. Install Firefox/WebKit only when a test needs them (`install firefox webkit`).
- Python: `pip install pytest-playwright` (or `playwright`), then `python -m playwright install
  chromium`; Python and Node of the same minor version share the downloaded browsers.
- Full command references live with the tool: `npx playwright cli --help`, `npx playwright test
  --help`, and the bundled agent guide in
  `node_modules/playwright-core/lib/tools/skills/playwright-cli/SKILL.md` (with `references/`).

## 3. playwright cli (interactive)

```sh
mkdir -p /tmp/pw && cd /tmp/pw             # it writes .playwright-cli/ (screenshots, logs) into the cwd
npx playwright cli -s=check open http://localhost:3000/ --browser chromium
npx playwright cli -s=check snapshot       # accessibility tree with [ref=eN]
npx playwright cli -s=check fill e6 "ada@example.com"
npx playwright cli -s=check click e9
npx playwright cli -s=check find "Welcome" # search the page text
npx playwright cli -s=check screenshot     # also: console, requests, route, eval, video-start
npx playwright cli -s=check close          # or close-all; `list` shows open sessions
```

- **`--browser chromium`**: without it the CLI uses the *Google Chrome* channel and fails with
  "Chromium distribution 'chrome' is not found" when Chrome is not installed.
- Headless by default (`--headed` to watch). Refs (`e9`) change after navigation: take a new
  `snapshot` before acting on a changed page.

## 4. Writing tests that hold

```ts
import { test, expect } from "@playwright/test";

test("sign in shows a welcome message", async ({ page }) => {
  await page.goto("/");
  await page.getByLabel("Email").fill("ada@example.com");
  await page.getByLabel("Password").fill(process.env.TEST_PASSWORD!);
  await page.getByRole("button", { name: "Sign in" }).click();
  await expect(page.getByRole("status")).toHaveText("Welcome, ada@example.com");
});
```

- **Locators by role, label, text, test id** (`getByRole("button", { name: "Save" })`,
  `getByLabel`, `getByTestId`); scope with `.filter()`, chaining, or `locator.within()` (1.64+).
  No CSS/XPath chains, no coordinates.
- **Web-first assertions** wait and retry: `await expect(locator).toHaveText(…)`, `toHaveCount`,
  `toBeVisible`. Never `page.waitForTimeout()`. Late data (an API answering after 600 ms) needs no
  extra waiting with these.
- Independent tests: each sets up its own state. Log in once and reuse it with `storageState`
  (`context.storageState({ path })`, then `newContext({ storageState: path })`); keep state files
  out of git.
- Let the config start the app: `webServer: { command, url, reuseExistingServer }` in
  `playwright.config.ts` starts and stops it, so no background server is left running.
- Run: `npx playwright test`, one test: `-g "sign in"`, watch: `--headed`, step through: `--debug`,
  explore: `--ui`.
- Reports: the default reporter prints a list (`dot` when `CI` is set) and writes **no** HTML report.
  For one: `reporter: [["list"], ["html", { open: "never" }]]` in the config (or `--reporter=html`),
  then `npx playwright show-report`.

## 5. Structure and visual checks

- **Accessibility-tree snapshots before pixel baselines**: `await expect(region).toMatchAriaSnapshot(yaml)`
  checks structure and text, and is the same on every machine.
- **Screenshot baselines** (`await expect(locator).toHaveScreenshot("card.png")`) compare pixels.
  A missing baseline is written and the test **fails** (default mode); `--update-snapshots=missing`
  writes missing ones and passes (1.64+); `--update-snapshots` rewrites all — only after looking at
  the change. Mask dynamic parts (`mask: [locator]`), set `maxDiffPixelRatio` sparingly.
- **Baselines can depend on the machine**: font resolution and text rendering differ between
  systems. A card using DejaVu Sans rendered at 360×153 px on Ubuntu 26.04 and 360×151 px in the
  official container (2,096 pixels different, so the host baseline failed there); a card using
  Arial, which resolves to Liberation Sans in both, matched pixel for pixel. Since you can't
  predict it per page, create and check baselines in one pinned environment (platform notes:
  container image).
- Whether something *looks* right (layout, overlap, contrast): take a screenshot and look at it
  with the vision model, with a concrete checklist.

## 6. Debugging, network, one-off scripts

- Failures: `use: { trace: "retain-on-failure" }` (or `"on-first-retry"`), then
  `npx playwright show-trace <trace.zip>`; the failure output also names `error-context.md` (page
  snapshot at failure) — read it first. `npx playwright show-report` opens the HTML report if one is
  configured (section 4).
- Network: `await page.route("**/api/items.json", r => r.fulfill({ json: [...] }))` to mock;
  `page.waitForResponse(url)` instead of sleeping; `context.setOffline(true)`.
- One-off script (Node ESM; Python is the same with `sync_playwright`). Save it **inside** a folder
  whose `node_modules` has Playwright: Node resolves `import { chromium } from "playwright"` from
  the script's location, not the current directory (`ERR_MODULE_NOT_FOUND` otherwise):
  `const b = await chromium.launch(); const p = await b.newPage(); await p.goto(url);
  await p.screenshot({ path: "page.png", fullPage: true }); await p.pdf({ path: "page.pdf" }); await b.close();`

## 7. Electron apps (experimental `_electron` API)

When you can start the app yourself (its `main.js` or the packaged executable), Playwright drives its
windows like pages:

```ts
import { test, expect, _electron as electron } from "@playwright/test";
test("save a note", async () => {
  const app = await electron.launch({ args: ["main.js"] });   // or { executablePath: "/path/to/app" }
  const win = await app.firstWindow();
  await win.getByLabel("Title").fill("Groceries");
  await win.getByRole("button", { name: "Save" }).click();
  await expect(win.getByRole("status")).toHaveText("Saved Groceries");
  console.log(await app.evaluate(({ app }) => app.getVersion()));   // main-process code
  await app.close();
});
```

- Needs a display: on servers run under `xvfb-run -a npx playwright test`.
- The npm `electron` package's `chrome-sandbox` is not set up on Linux: running `npx electron`
  directly aborts ("SUID sandbox helper … owned by root and has mode 4755"); the Playwright-launched
  test above worked as is (Electron 45, Playwright 1.65.2). Don't chmod/chown in `node_modules`
  without the user's OK.
- Installed Electron apps you can't relaunch with Playwright: desktop-ui-automation (AT-SPI, with
  the app's accessibility switched on).

## 8. Recent changes (1.63-1.65) that explain surprises

- **1.65**: `click`/`fill`/`check`/… wait until the element is not `inert` (an action inside an inert
  section now times out); TypeScript class fields follow `useDefineForClassFields` — a page-object
  field like `readonly submit = this.page.getByRole(…)` with a constructor parameter property now
  throws: move it into the constructor; sharded runs with no tests fail (`--pass-with-no-tests`);
  cookies match per RFC 6265; Bun runs tests; failure-only reports.
- **1.64**: `locator.within()`; device descriptors now set `screen` (media queries see it; opt out
  with `screen: undefined`); `--update-snapshots=missing` passes; elements in hidden iframes count
  as hidden; JSX in tests follows `tsconfig`.
- **1.63**: test locks, locating across frames, visible-only locators, aria and screen snapshots in
  traces. **1.62**: `npx playwright cli` and `npx playwright mcp` bundled.

## 9. Test agents: plan → generate → heal

Playwright's test agents (`npx playwright init-agents --loop=vscode|claude|codex|opencode`) split
test creation into three steps; follow the same loop with the tools above:

1. **Plan**: explore the app with `playwright cli` (snapshots, clicks), write the scenarios as a
   Markdown test plan (`specs/<area>.md`: steps and expected results), starting from a seed test
   that sets up the app (login, fixtures).
2. **Generate**: turn each scenario into a spec with role locators and web-first assertions
   (recording or codegen gives a first draft).
3. **Heal**: run the suite; for each failure read `error-context.md` and the trace, fix the test if
   the app changed legitimately, report a bug if the app is wrong. Never "fix" by adding sleeps or
   loosening assertions until they pass.

## 10. Safety

- Test local or staging environments. Real accounts, purchases, messages or deletions only when the
  user explicitly asks.
- No credentials in test code or commits: environment variables, a secrets file outside git, and
  `storageState` files in `.gitignore`.
- Close browser sessions you open (`playwright cli close-all`); remove `.playwright-cli/` and
  `test-results/` when they contain sensitive pages.
