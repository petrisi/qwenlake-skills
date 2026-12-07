## Windows: setup

Everything in SKILL.md applies; the commands are the same in PowerShell. Browsers go per user to
`%LOCALAPPDATA%\ms-playwright` (Chromium, the headless shell, ffmpeg); no system packages.

- In PowerShell `npx` is `npx.ps1`. Call project tools through npx or their **`.ps1`** shim
  (`node_modules\.bin\playwright.ps1`): the `.cmd` shim runs through cmd.exe, where `<`, `>`, `&`,
  `|` and `^` in an argument break the command ("The system cannot find the file specified").
- `python3` is only the Microsoft Store alias (exit 9009): a `webServer.command` such as
  `python3 -m http.server` fails. Use `python`, or
  `${process.platform === "win32" ? "python" : "python3"} -m http.server …`.
- Screenshot baselines are stored per platform (`featured-card-chromium-win32.png`) and differ from
  Linux ones: generate them where CI runs them, or run visual tests in the Linux container (Docker
  Desktop/WSL2) on every machine.
- `playwright cli` without `--browser` needs Google Chrome ("Chromium distribution 'chrome' is not
  found"); an installed Edge is not used. Pass `--browser chromium` (or `msedge`).

## Windows: failed logons and account lockout

Chromium-based browsers started with a new profile check whether the Windows account has a blank
password, which is logged as **a failed logon**. The default policy locks the account after 10
failures in 10 minutes, and a locked account also blocks SSH. Measured with Playwright 1.65.2:

| Launch | Failed logons |
|---|---|
| `npx playwright test` headless (the default headless shell), any number of workers | 0 |
| `--headed`, `--debug`, `--ui`, `channel: "chromium"`/`"msedge"`/`"chrome"` | 1 per browser launch |
| `playwright cli … open` (full browser) | 1 per `open` |
| the same with one reused profile (`--profile`, `launchPersistentContext`) | 1 on first use, then 0 |

So keep test runs headless, and give interactive and scripted full-browser sessions a fixed
profile folder:

```powershell
$pw = Join-Path (Get-Location) 'node_modules\.bin\playwright.ps1'      # from the project folder
$work = Join-Path $env:TEMP 'pw-cli'; New-Item -ItemType Directory -Force $work | Out-Null; Push-Location $work
& $pw cli -s=check open http://127.0.0.1:4173/ --browser chromium --profile "$env:LOCALAPPDATA\qwenlake\pw-cli-profile"
& $pw cli -s=check snapshot
& $pw cli -s=check close
Pop-Location
```

```powershell
Set-Content one-off.mjs @'
import { chromium } from "@playwright/test";
import path from "node:path";
const ctx = await chromium.launchPersistentContext(path.join(process.env.LOCALAPPDATA, "qwenlake", "pw-profile"), { channel: "chromium" });
const page = ctx.pages()[0] ?? await ctx.newPage();
await page.goto("http://127.0.0.1:4173/");
await page.screenshot({ path: "page.png", fullPage: true });
await ctx.close();
'@
node one-off.mjs
```

The one-off script lives in the project folder, so `@playwright/test` resolves (SKILL.md §6).
`chromium.launch()` without a channel uses the headless shell and needs no fixed profile.
Secrets for tests: `$env:TEST_PASSWORD = "…"` (current session only).
