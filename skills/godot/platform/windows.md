## Windows notes

- Use `godot_console.exe` (winget link) or the zip's `*_console.exe` for anything scripted;
  `godot.exe` is a GUI program and prints nothing to the terminal.
- winget: `GodotEngine.GodotEngine` (current); the `.Mono` package can lag a release: use the zip.
- Paths: templates `%APPDATA%\Godot\export_templates\4.8.stable[.mono]\`, user data
  `%APPDATA%\Godot\app_userdata\<project name>\`, editor settings `%APPDATA%\Godot\`.
- PowerShell: pass arguments after `--` as usual; quote paths with spaces. In JSON steps
  files use forward slashes (`C:/out/shot.png`).
- Over SSH (session 0) and in VMs: rendering works but falls back to OpenGL 3 on llvmpipe
  (`D3D12CreateDevice failed` is expected); screenshots are valid, lighting differs from a GPU.
- After installing the .NET SDK, open a new terminal (SSH: restart `sshd`) so `dotnet` is on PATH.
- `--import`/export may end with exit code 3221225477 (0xC0000005) after finishing: judge by the output.
