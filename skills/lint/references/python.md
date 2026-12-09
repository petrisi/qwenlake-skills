# Python

The command is `python3` on Linux and `python` (or `py`) on Windows; there `python3` can be the
Microsoft Store stub (exit code 9009).

## Project linter

The project configures ruff when it has `ruff.toml`, `.ruff.toml` or a `[tool.ruff]` section in
`pyproject.toml`. Then use its rules:

```sh
ruff check --no-cache --output-format concise <files>
```

Other project linters (flake8 with `.flake8` or `[flake8]` in `setup.cfg`, pylint with
`.pylintrc`): run them the same way, on the changed files.

## Default: ruff, errors only

```sh
ruff check --no-cache --select E9,F --ignore F403,F405 --output-format concise <files>
```

- `E9` = syntax errors, `F` = the pyflakes checks: undefined names (`F821`, a NameError at run
  time), unused imports (`F401`) and variables (`F841`), redefinitions, bad comparisons.
- Ruff's own default rules also include style (import order `I001`, `dict()` calls `C408`):
  noise for scripts, so they are not selected.
- `--no-cache`: no `.ruff_cache` folder in the project.
- `F403`/`F405` are ignored because `from x import *` (build123d, tkinter) flags every name it
  brings in. A star import also hides undefined names: ruff cannot report them in that file.

Without ruff, the same F checks: `python -m pyflakes <files>` (when the module is installed).

## Syntax only

```sh
python -c "import sys; compile(open(sys.argv[1],'rb').read(), sys.argv[1], 'exec')" <file>
```

No output means the syntax is valid. One file per call. Writes nothing (`python -m py_compile`
would leave a `__pycache__` folder in the project).

## Type checkers

Only when the project already uses one: mypy (`mypy.ini`, `[tool.mypy]`), pyright
(`pyrightconfig.json`, `[tool.pyright]`), ty (`ty.toml`, `[tool.ty]`). Run the project's command.
Do not type-check untyped scripts: the output buries the real errors.

## Install (ask the user first)

- ruff: `pipx install ruff` or `uv tool install ruff`; Windows also
  `winget install --id astral-sh.ruff --exact`.
- pyflakes: `python -m pip install --user pyflakes`.
