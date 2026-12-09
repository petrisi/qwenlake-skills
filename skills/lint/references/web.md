# HTML, CSS, JavaScript, TypeScript

## Project linters

Use the project's linter when it has its config file, and run its installed copy with
`npx --no --` (it fails instead of downloading):

| Config file | Command |
|---|---|
| `eslint.config.js` / `.mjs` / `.cjs` / `.ts` (or old `.eslintrc*`) | `npx --no -- eslint <files>` |
| `.stylelintrc*`, `stylelint.config.*` | `npx --no -- stylelint <files>` |
| `.oxlintrc.json` | `npx --no -- oxlint <files>` |
| `biome.json`, `biome.jsonc` | `npx --no -- biome lint --reporter=concise <files>` |
| `.htmlvalidate.json` (or `.js`, `.cjs`, `.mjs`) | `npx --no -- html-validate -f text <files>` |
| `tsconfig.json` (type errors) | `npx --no -- tsc --noEmit -p .` (whole project) |

## Biome: JS, TS, JSX, CSS, JSON, and the `<style>`/`<script>` in HTML

```sh
biome lint --reporter=concise --max-diagnostics=none <files>
```

Not installed, after the user agreed:
`npx --yes @biomejs/biome@2 lint --reporter=concise --max-diagnostics=none <files>`.

- Works without a config file (recommended rules).
- `×` = error, `!` = warning; `parse:` lines are syntax errors.
- Not reported by default: undeclared variables (a typo in a name). Type errors need `tsc`.

## html-validate: HTML structure and accessibility

After the user agreed (no project config):

```sh
npx --yes html-validate@11 --preset standard,a11y -f text <files>
```

- `standard,a11y` = HTML conformance (misnesting, unclosed or stray tags, duplicate ids,
  deprecated elements, missing `lang`) plus accessibility (missing `alt`). The default preset
  (`recommended`) adds style rules such as no inline `style`.
- With a project config: the `npx --no --` command in the table above.
- Version 11 needs Node.js 22.22+ or 24.8+ (`node --version`). On Node.js 20: `html-validate@9`.
- Windows with `html-validate@9`: relative paths with forward slashes (`pages/index.html`). With
  backslashes it reports "No files matching patterns" and checks nothing (version 11 is fine).

For an .html file run both: html-validate checks the markup, biome the CSS and JS inside it.

## Syntax only

```sh
node --check <file>
```

No output means valid. Plain JavaScript only: .js, .mjs, .cjs (not .ts or .jsx).

## Install (ask the user first)

npx downloads into the npm cache (the first run takes a while); nothing is installed in the project.
Standalone biome: `npm install --global @biomejs/biome` or Windows
`winget install --id BiomeJS.Biome --exact`.
