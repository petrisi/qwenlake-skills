# JSON, YAML, TOML, GitHub Actions

## JSON

Biome (see references/web.md): `biome lint --reporter=concise <files>`.
Syntax only:

```sh
python -c "import sys,json; json.load(open(sys.argv[1],encoding='utf-8'))" <file>
```

No output means valid; on error the last line gives line and column.

## YAML

The project configures yamllint when it has `.yamllint`, `.yamllint.yaml` or `.yamllint.yml`:
`yamllint -f parsable <files>`. Otherwise:

```sh
yamllint -d relaxed -f parsable <files>
```

`relaxed` drops style warnings such as a missing `---`; duplicate keys and syntax errors stay.

Without yamllint, a syntax check with PyYAML (when installed). It does not report duplicate keys:

```sh
python -c "import sys,yaml; yaml.safe_load(open(sys.argv[1],encoding='utf-8'))" <file>
```

## GitHub Actions workflows

```sh
actionlint -oneline .github/workflows/<file>.yml
```

- Name the files: without arguments actionlint needs a git repository.
- Reports expression and type errors, untrusted input used in `run:` (script injection), and the
  shell in `run:` steps through shellcheck when that is installed.

## TOML

```sh
python -c "import sys,tomllib; tomllib.load(open(sys.argv[1],'rb'))" <file>
```

Python 3.11+. No output means valid; the last line of an error gives line and column
(duplicate keys included).

## Install (ask the user first)

- yamllint: `pipx install yamllint`; Linux also `sudo apt install yamllint`.
- actionlint: Windows `winget install --id rhysd.actionlint --exact` (`kjanat.actionlint` is a
  different package); Linux: the release archive from github.com/rhysd/actionlint/releases.
