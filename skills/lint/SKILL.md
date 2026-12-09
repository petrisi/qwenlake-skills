---
name: lint
description: Lint source code and find syntax errors with deterministic tools - Python, HTML, CSS, JavaScript, TypeScript, JSON, shell scripts (bash, sh), PowerShell, Rust, YAML, TOML, GitHub Actions workflows. Use after writing or changing code files, before reporting the task done, or when asked to lint, validate or check code. Not for formatting code, running tests, or reviewing design by reading.
compatibility: Works with nothing installed (syntax checks with Python, Node.js, bash or PowerShell, whichever is present); linters run when installed, or through npx (Node.js 20+) once the user agrees.
metadata:
  platforms: linux, windows
  tags: lint, linter, syntax error, static analysis, html validation, valid markup, accessibility, a11y, invalid json, invalid yaml, ruff, pyflakes, biome, html-validate, eslint, stylelint, oxlint, tsc, typescript, shellcheck, psscriptanalyzer, clippy, yamllint, actionlint, json, toml
  verified-linux: "2026-12-09"
  verified-windows: "2026-12-09"
  sources: "Checked 2026-12-09 against releases and docs: ruff 0.17.6, Biome 2.6.10, html-validate 11.27 (and 9.7 on Node 20), ESLint 10.16, TypeScript 7.0.2, oxlint 1.97, ShellCheck 0.11/0.12, PSScriptAnalyzer 1.25.0, clippy (Rust stable), yamllint 1.37, actionlint 1.7.12; every command run on planted-bug files and on pages and scripts written by qwenlake sessions (tests/lint/run.py)"
---

# Lint

Run a deterministic linter or syntax checker on every source file you wrote or changed, fix what it finds, then report.

## Which checker

For each file, use the first that applies:

1. **The project's own linter**, when the project configures one (the config files are listed in
   the reference file). Run the project's installed copy: `npx --no -- <tool>` for npm tools
   (it fails instead of downloading), otherwise the tool on PATH.
2. **The default linter** in the table, when it is installed, or through npx once the user agreed.
3. **The syntax check** in the table.
4. Nothing available: report the file as not checked. A missing tool is never "clean".

| Files | Default linter | Syntax check | Commands |
|---|---|---|---|
| .py | ruff, else pyflakes | Python `compile()` | references/python.md |
| .html | html-validate and biome | | references/web.md |
| .js .mjs .cjs .jsx .ts .tsx .css | biome | `node --check` (.js .mjs .cjs) | references/web.md |
| .json .yaml .yml .toml, GitHub workflows | biome (.json), yamllint, actionlint | Python json / yaml / tomllib | references/data.md |
| .sh .bash | shellcheck | `bash -n` | references/shell.md |
| .ps1 .psm1 | PSScriptAnalyzer | PowerShell parser | references/shell.md |
| .rs | cargo clippy | `cargo check` | references/rust.md |

Read the reference file before the first check of that file type: it has the exact commands.

## Rules

- Lint the files you wrote or changed, not the whole project (Rust: the crate).
- Never install a tool without asking the user. `npx <tool>` downloads from npm: that is
  installing too. After the user agrees, use the pinned major version given in the reference file.
- No `--fix` and no formatters unless the user asks: they rewrite whole files.
- Do not create or change linter config files in the user's project.
- Fix errors, then run the check again. Fix a warning when it points at a real problem;
  otherwise leave it and mention it.
- Read the output: some tools report warnings and still succeed (clippy).

## Report

One line when done, for example:
`Checked: ruff (2 files), html-validate + biome (index.html): 3 errors fixed, 1 warning left (Write-Host). Not checked: style.css (no CSS linter, npx not approved).`
