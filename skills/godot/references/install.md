# Install, upgrade and verify Godot

Two builds per release: **standard** (GDScript) and **.NET** (adds C#; also runs GDScript).
Install the .NET build only when C# is needed; both can live side by side. Latest release:
`https://github.com/godotengine/godot/releases/latest` (tag `4.8-stable`); assets:

| Asset | Use |
|---|---|
| `Godot_v4.8-stable_win64.exe.zip` | Windows editor + console exe |
| `Godot_v4.8-stable_mono_win64.zip` | Windows .NET build |
| `Godot_v4.8-stable_linux.x86_64.zip` | Linux editor |
| `Godot_v4.8-stable_mono_linux_x86_64.zip` | Linux .NET build |
| `Godot_v4.8-stable_export_templates.tpz` (1.3 GB) | export templates (standard) |
| `Godot_v4.8-stable_mono_export_templates.tpz` | export templates (.NET) |

Check the newest version: `gh api repos/godotengine/godot/releases/latest --jq .tag_name`
or open the releases page.

## Windows

```powershell
winget install --id GodotEngine.GodotEngine -e --source winget    # standard build, current
godot_console --version        # winget adds godot.exe and godot_console.exe links
```
- Use `godot_console.exe` from scripts and terminals: `godot.exe` is a GUI program and its
  output does not reach the terminal.
- `GodotEngine.GodotEngine.Mono` (the .NET build) lagged a release behind (4.7.2 when 4.8
  was out). Check `winget show GodotEngine.GodotEngine.Mono`; if older, install from the zip:
```powershell
$d = "$env:LOCALAPPDATA\Programs\Godot-dotnet"
Invoke-WebRequest https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_mono_win64.zip -OutFile $env:TEMP\gd.zip
Expand-Archive -Force $env:TEMP\gd.zip $d
& "$d\Godot_v4.8-stable_mono_win64\Godot_v4.8-stable_mono_win64_console.exe" --version
```
  Keep the `GodotSharp` folder next to the exe.
- .NET SDK: `winget install --id Microsoft.DotNet.SDK.10 -e`. A new SSH session (or a
  restarted sshd) is needed before `dotnet` is on PATH.

## Linux

```sh
mkdir -p ~/.local/opt/godot && cd ~/.local/opt/godot
curl -LO https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
unzip -o Godot_v4.8-stable_linux.x86_64.zip
ln -sf ~/.local/opt/godot/Godot_v4.8-stable_linux.x86_64 ~/.local/bin/godot
godot --version
```
- .NET build: same with the `mono_linux_x86_64` zip; keep `GodotSharp/` beside the binary;
  link it as `godot-dotnet`. .NET SDK: `sudo apt install dotnet-sdk-10.0` (Ubuntu 26.04), or
  without root:
  ```sh
  curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
  bash /tmp/dotnet-install.sh --channel 10.0 --install-dir ~/.dotnet
  export DOTNET_ROOT=$HOME/.dotnet PATH=$HOME/.dotnet:$PATH     # add to ~/.profile
  ```
- Flathub `org.godotengine.Godot` works for desktop use, but the sandbox gets in the way of
  scripted use; prefer the zip. The Snap packages are unmaintained: do not use them.
- Servers and containers: rendered runs need X11/Wayland or `xvfb-run` (package `xvfb`),
  plus Mesa (`libgl1`, `libegl1`, `mesa-vulkan-drivers` for Vulkan on llvmpipe) and
  `fontconfig`. Headless runs need none of these.

## Export templates

Must match the editor version exactly (`version.txt` = `4.8.stable`). Install only what you
export (the full set is 2 GB unpacked):

| OS | Folder |
|---|---|
| Linux | `~/.local/share/godot/export_templates/4.8.stable/` |
| Windows | `%APPDATA%\Godot\export_templates\4.8.stable\` |

```sh
D=~/.local/share/godot/export_templates/4.8.stable; mkdir -p $D
unzip -j Godot_v4.8-stable_export_templates.tpz "templates/*" -d $D     # .tpz is a zip
```
```powershell
$d = "$env:APPDATA\Godot\export_templates\4.8.stable"; $t = "$env:TEMP\gdtpl"
Copy-Item Godot_v4.8-stable_export_templates.tpz "$env:TEMP\tpl.zip"    # Expand-Archive wants .zip
Expand-Archive "$env:TEMP\tpl.zip" $t; New-Item -ItemType Directory -Force $d | Out-Null
Move-Item -Force "$t\templates\*" $d; Remove-Item -Recurse $t, "$env:TEMP\tpl.zip"
```
The .NET build needs `Godot_v4.8-stable_mono_export_templates.tpz`, installed into a folder
named after its `version.txt`: `4.8.stable.mono` (beside `4.8.stable`). For one platform
only: `unzip -j <tpz> templates/version.txt templates/linux_release.x86_64 -d <folder>`.

## Verify the install

1. `godot --version` (Windows `godot_console --version`) prints `4.8.stable...`.
2. A throwaway project with one scene runs: `godot --headless --path P --quit-after 10`, exit 0.
3. Rendering works: `playtest.gd ... --shot` produces a non-empty PNG (Linux without a
   display: `xvfb-run -a`).
4. C#: `dotnet --list-sdks` shows 10.0; a hand-written project (`references/csharp.md`)
   passes `dotnet build`.
5. Export: `--export-release` of a small project creates a runnable file.

## Upgrade

Install the new version beside the old one, then open each project once with the new
version (`--headless --import`) and run its checks. Commit the changed files: Godot
rewrites `.tscn`, `.import` and `project.godot` (`config/features`). Install matching
export templates; update `Godot.NET.Sdk/<version>` in `.csproj` for C#. Read the release's
migration notes ("Upgrading from Godot 4.x to 4.y" in the docs) for breaking changes.

## Troubleshooting

| Symptom | Fix |
|---|---|
| No output on Windows | use `godot_console.exe` (or the `_console.exe` of the zip) |
| `Unable to create DisplayServer, all display drivers failed` | no display: add `--headless`, or run under `xvfb-run -a` |
| `D3D12CreateDevice failed` / "switching to OpenGL 3" | VM or SSH session without GPU: Godot falls back to Compatibility (llvmpipe); works, slower, lighting differs |
| `--import` / `--export-release` exit 1, 134 or 0xC0000005 after finishing | 4.8 shutdown issue; if the output exists and there are no other `ERROR:` lines, the work is complete |
| `Could not resolve SDK "Godot.NET.Sdk"` | `dotnet nuget list source` must include nuget.org: `dotnet nuget add source https://api.nuget.org/v3/index.json -n nuget.org` |
| `Cannot instantiate C# script because the associated class could not be found` | run `dotnet build`; class name must equal the file name; class must be `partial` |
| `No export template found` | templates missing or wrong version folder |
| `Started the engine as root` warning | `GODOT_SILENCE_ROOT_WARNING=1` |
