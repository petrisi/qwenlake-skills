# Shell scripts and PowerShell

## sh, bash: ShellCheck

```sh
shellcheck -f gcc <files>
```

- Levels: error, warning, note. Notes matter too: `SC2086` (quote the variable) breaks on file
  names with spaces.
- Checks sh, bash, dash and ksh (from the shebang); not zsh.
- Project settings in `.shellcheckrc` are read automatically.

Syntax only: `bash -n <file>` (no output means valid). On Windows `bash` comes with Git for
Windows, when installed.

## PowerShell: PSScriptAnalyzer

```powershell
Invoke-ScriptAnalyzer -Path .\script.ps1 | ForEach-Object { "$($_.ScriptName):$($_.Line): $($_.Severity) $($_.RuleName): $($_.Message)" }
```

- Reports syntax errors too (severity `ParseError`).
- Project settings: add `-Settings .\PSScriptAnalyzerSettings.psd1` when the file exists.
- Judge these warnings: `PSAvoidUsingWriteHost` is fine in scripts run by hand;
  `PSAvoidUsingCmdletAliases` and `PSAvoidUsingInvokeExpression` (injection risk) are worth fixing.

Syntax only, built into PowerShell:

```powershell
$e = $null; $null = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path .\script.ps1).Path, [ref]$null, [ref]$e); $e | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" }
```

No output means valid.

## Install (ask the user first)

- ShellCheck: Linux `sudo apt install shellcheck` (or dnf); Windows
  `winget install --id koalaman.shellcheck --exact`.
- PSScriptAnalyzer: `Install-PSResource PSScriptAnalyzer` (PowerShell 7.4+), else
  `Install-Module PSScriptAnalyzer -Scope CurrentUser`.
