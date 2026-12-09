# Shell scripts and PowerShell

## sh, bash: ShellCheck

```sh
shellcheck -f gcc <files>
```

- Levels: error, warning, note. Notes matter too: `SC2086` (quote the variable) breaks on file
  names with spaces.
- Checks sh, bash, dash and ksh (from the shebang); not zsh.
- Project settings in `.shellcheckrc` are read automatically.

Syntax only: `bash -n <file>` (no output means valid). On Windows bash comes with Git for
Windows but is not on PATH: `& "C:\Program Files\Git\bin\bash.exe" -n <file>`.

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
- PSScriptAnalyzer, PowerShell 7.4+:
  `Install-PSResource PSScriptAnalyzer -Repository PSGallery -TrustRepository`
  (without `-Repository PSGallery -TrustRepository` it waits for a prompt or prints a false error).
  Windows PowerShell 5.1: `Install-PackageProvider NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force`
  first, then `Install-Module PSScriptAnalyzer -Scope CurrentUser -Force`.
