## Linux: browsers and system packages

- `npx playwright install chromium` downloads Chromium and its headless shell (~130 MB download,
  ~700 MB in `~/.cache/ms-playwright` with the bundled ffmpeg for videos).
- `npx playwright install-deps` (or `install --with-deps`) installs system libraries with sudo.
  Its package list targets the officially supported releases (Ubuntu 22.04/24.04, Debian 12/13): on
  newer ones it can be wrong — on Ubuntu 26.04 its list (29 packages for `chromium`, 77 for all
  browsers) included packages that were already installed and 32-bit (`:i386`) ones. **Run
  `install-deps --dry-run chromium` first**, check with `dpkg -l`, and install only what is really
  missing. A desktop system usually runs headless Chromium without it;
  for pages in Chinese, Japanese, Thai etc. install fonts (`fonts-noto-cjk`, `fonts-wqy-zenhei`,
  `fonts-ipafont-gothic`, `fonts-tlwg-loma-otf`).
- Servers without a display run headless (the default). For `--headed` on a server, start it under
  `xvfb-run -a`.

## Linux: pinned environment for screenshot baselines

The official image contains the browsers and fonts for one Playwright version. Use the tag that
matches `@playwright/test` in the project (here 1.65.2); ~1 GB download, ~2.6 GB on disk:

```sh
podman pull mcr.microsoft.com/playwright:v1.65.2-noble      # or docker
podman run --rm --userns=keep-id --network host --ipc host -v "$PWD":/work:Z -w /work \
  mcr.microsoft.com/playwright:v1.65.2-noble npx playwright test --update-snapshots=missing
```

- `--network host` lets the tests reach a server on the host (or let `webServer` start it inside).
- `--ipc host` (or `--shm-size=1g`) avoids Chromium crashes from the small default shared memory.
- Generate **and** check baselines with this same command, locally and in CI. Baselines made on the
  host can fail inside it (and vice versa) whenever fonts resolve or render differently.
- Rootless Podman leaves no service behind; `podman rmi <image>` removes it.

## Linux: Python equivalents

```sh
python3 -m venv .venv && .venv/bin/pip install pytest-playwright && .venv/bin/python -m playwright install chromium
```

```python
from playwright.sync_api import sync_playwright, expect
with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page()
    page.goto("http://127.0.0.1:3000/")
    expect(page.get_by_role("list", name="Product list").get_by_role("listitem")).to_have_count(4)
    page.get_by_test_id("featured").screenshot(path="card.png")
    browser.close()
```

pytest: test functions take a `page` fixture (`def test_x(page): page.goto(...)`), run with
`pytest --browser chromium --tracing retain-on-failure`. Assertions: `expect(...).to_have_text()`.
