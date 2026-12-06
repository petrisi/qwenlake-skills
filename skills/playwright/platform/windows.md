## Windows (not yet verified on a Windows machine)

Everything in SKILL.md applies; commands are the same in PowerShell (`npx playwright test`,
`npx playwright cli …`). Browsers are installed per user in `%LOCALAPPDATA%\ms-playwright`; no
system packages are needed.

- Screenshot baselines are stored per platform (`…-chromium-win32.png`) and differ from Linux ones:
  generate them where CI runs them, or run visual tests in the Linux container (Docker Desktop/WSL2)
  on every machine.
- Paths in `playwright.config.ts` work with forward slashes; environment variables for secrets:
  `$env:TEST_PASSWORD = "…"` (current session only).
- `npx playwright cli` without `--browser chromium` uses installed Google Chrome or Edge when
  present (`--browser msedge`), which then differs from the test runner's bundled Chromium.
