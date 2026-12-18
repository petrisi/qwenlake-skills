## Linux notes

- Install from the official zip into `~/.local/opt/godot` and link `~/.local/bin/godot`;
  avoid the unmaintained Snap packages.
- Paths: templates `~/.local/share/godot/export_templates/4.8.stable[.mono]/`, user data
  `~/.local/share/godot/app_userdata/<project name>/`, editor settings `~/.config/godot/`.
- No display (SSH, containers, CI): `--headless` for logic; `xvfb-run -a godot ...` for
  screenshots and the editor (packages `xvfb`, `libgl1`, `libegl1`, `mesa-vulkan-drivers`,
  `fontconfig`). Forward+ runs on llvmpipe's Vulkan; `--rendering-driver opengl3` is faster.
- As root (containers): `export GODOT_SILENCE_ROOT_WARNING=1`.
- `--import`/export may end with exit 134 (abort) after finishing: judge by the output.
- Exported binaries: `chmod +x`; they need a desktop session with OpenGL 3.3 or Vulkan.
