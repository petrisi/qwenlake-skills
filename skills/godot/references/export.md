# Exporting builds

Needs: export templates of the exact engine version (`install.md`), an `export_presets.cfg`
in the project root, and the command line:
```sh
G --headless --path . --export-release "<preset name>" <output file>
G --headless --path . --export-debug   "<preset name>" <output file>    # with debug features
G --headless --path . --export-pack    "<preset name>" build/game.pck   # data only (patches, mods)
```
The output folder must exist. 4.8 can exit non-zero (134, 0xC0000005) after a finished
export: check that the file exists and there are no `ERROR:` lines other than
`Parameter "singleton" is null`.

## export_presets.cfg (tested)

```ini
[preset.0]

name="Linux"
platform="Linux"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="tools/*, test/*, addons/gut/*"
export_path=""

[preset.0.options]

binary_format/embed_pck=true
binary_format/architecture="x86_64"

[preset.1]

name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="tools/*, test/*, addons/gut/*"
export_path=""

[preset.1.options]

binary_format/embed_pck=true
binary_format/architecture="x86_64"
application/modify_resources=false

[preset.2]

name="Web"
platform="Web"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="tools/*, test/*, addons/gut/*"
export_path=""

[preset.2.options]

variant/thread_support=false
```
- Exclude test code and test addons: exporting GUT gives `Cannot set object script` errors.
- Unlisted options take defaults. `embed_pck=true` gives one file; otherwise a `.pck` beside it.
- Include non-resource files the game reads at runtime (`.json`, `.txt`, `.csv` data):
  `include_filter="data/*.json"`.
- Windows icon and version info need `application/modify_resources=true` and `rcedit`
  configured in editor settings; leave `false` when building headless without it.
- Cross-export works: Windows `.exe` can be exported on Linux and the reverse (not signed).

## Platforms

| Platform | Notes |
|---|---|
| Windows | `game.exe` (+ `.pck` if not embedded); also `*_console.exe` with debug export to see output |
| Linux | `game.x86_64`; mark executable; needs a desktop with OpenGL/Vulkan |
| Web | Compatibility renderer (`renderer/rendering_method="gl_compatibility"`), output `index.html` + `.js` `.wasm` `.pck`; serve over HTTP (not `file://`). With `thread_support=true` the server must send `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`. No C# web export in 4.8. |
| Android | Android SDK + JDK + debug keystore configured in editor settings; see the `android-development` skill for the SDK. Gradle builds need `android_source.zip` from the templates. |
| macOS / iOS | export on any OS; signing and notarization need a Mac and Apple account |

C# projects export with the `.mono` templates and produce a `data_<Assembly>_<platform>`
folder that must ship next to the binary (`csharp.md`).

## Checks after export

1. File exists and has a plausible size (desktop builds ~75 MB uncompressed).
2. It starts: `build/game.x86_64 --headless --quit-after 120` (Windows:
   `build\game.exe --headless --quit-after 120`), exit 0, no `ERROR`/`SCRIPT ERROR` lines.
3. A rendered check of the same project version: `playtest.gd` with a `shot` before export.
4. Web: serve `build/web` (`python -m http.server`) and load it in a browser (the
   `playwright` skill can take a screenshot); check the browser console for errors.
5. Saves and settings go to `user://`; nothing writes to `res://`.

## Size and startup

- Remove unused assets (`export_filter="resources"` with the main scenes listed, or excludes).
- Compress textures appropriately in their `.import` settings (VRAM compression for 3D).
- A custom export template without unused modules shrinks builds a lot (needs building Godot).
