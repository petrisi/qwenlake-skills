## Linux: install tui-test

A single binary (x86_64 and aarch64, glibc 2.35+ or musl builds). Verify downloads; ask before
installing. With the GitHub CLI:

```sh
d=$(mktemp -d) && cd "$d"
gh release download -R microsoft/tui-test -p 'tui-test-x86_64-unknown-linux-gnu.tar.gz'
gh api repos/microsoft/tui-test/releases/latest --jq '.assets[] | select(.name=="tui-test-x86_64-unknown-linux-gnu.tar.gz") | .digest'
sha256sum tui-test-x86_64-unknown-linux-gnu.tar.gz      # must equal the digest above
tar -xzf tui-test-*.tar.gz && install -m 755 tui-test ~/.local/bin/ && tui-test --version
```

The project also offers `curl -fsSL https://tui-test.dev/install.sh | sh` and Homebrew; read the
script before piping it to a shell. Libraries: `pip install tui-test` (Python 3.8+, asyncio API:
`async with TuiTest.ephemeral() as t: await t.run("app"); await t.get_by_text("Ready").expect();
await t.keyboard.press("F2")`), `npm install @microsoft/tui-test` (Node 20+, ESM).

**PNG/GIF captures and emoji**: the renderer needs an *outline* font for emoji and symbols
(colour-bitmap emoji fonts like Noto Color Emoji are not used). Without one, a screen with 💡
fails with "could not render glyphs". Install `fonts-symbola` (Debian/Ubuntu), or set
`TUI_TEST_RECORDING_FONT_FAMILIES`; SVG screenshots need no fonts.

## Linux: tmux fallback

Available on most servers. Always a **private server** (`-L name`, `-f /dev/null` for no user
config), a fixed size, and poll `capture-pane` instead of sleeping:

```sh
sock=test-$$
tmux -L $sock -f /dev/null new-session -d -s app -x 100 -y 30 "myapp --flag"
waitfor() { for i in $(seq 100); do tmux -L $sock capture-pane -p -t app | grep -q -- "$1" && return 0; sleep 0.1; done; return 1; }
waitfor "Ready"
tmux -L $sock send-keys -t app -l "hello"      # -l: literal text
tmux -L $sock send-keys -t app Enter           # key names: Enter Escape Tab F2 Up C-c M-x
waitfor "Saved"
tmux -L $sock capture-pane -p -t app           # screen text; -e keeps colour escapes; -J joins wraps
tmux -L $sock display -p -t app '#{cursor_x},#{cursor_y}'
tmux -L $sock kill-server                      # always
```

Exit status: start the session empty, `set-option -t app remain-on-exit on`, then
`respawn-pane -k -t app "myapp"`; when `#{pane_dead}` is `1`, `#{pane_dead_status}` is the code.

## Linux: pexpect (line-based prompts) and pyte (screen grid)

```python
import pexpect
c = pexpect.spawn("python3 setup.py", encoding="utf-8", timeout=10, dimensions=(24, 80))
c.expect("Your name: "); c.sendline("Ada")
c.expect(r"\[y/N\] ");    c.sendline("y")        # expect() takes regular expressions
c.expect(pexpect.EOF); c.close(); assert c.exitstatus == 0
```

For full-screen apps feed the output into a pyte screen and assert on `screen.display` (a list of
row strings). `ByteStream` takes bytes, so spawn the child **without** `encoding`, and catch both
timeouts and the end of output:

```python
import pexpect, pyte, time
screen = pyte.Screen(80, 24); stream = pyte.ByteStream(screen)
child = pexpect.spawn("myapp", dimensions=(24, 80), env={"TERM": "xterm-256color", "LANG": "C.UTF-8", "PATH": "/usr/bin:/bin"})
deadline = time.time() + 10
while time.time() < deadline and not any("Ready" in row for row in screen.display):
    try:
        stream.feed(child.read_nonblocking(65536, timeout=0.2))
    except pexpect.TIMEOUT:
        pass
    except pexpect.EOF:
        break                                  # the app exited
assert any("Ready" in row for row in screen.display)
```
Packages: `python3-pexpect python3-pyte` (Debian/Ubuntu) or `pip install pexpect pyte`.

## Linux: VHS tapes (scripted demo GIFs)

VHS 2 (December 2026) renders the terminal itself: it **no longer needs ttyd or a browser**
(older guides say otherwise). Install from the GitHub release (`vhs_<ver>_Linux_x86_64.tar.gz`,
check it against `checksums.txt`) or `go install charm.land/vhs/v2@latest`. It still needs
**ffmpeg** on PATH for its GIF/MP4 output ("ffmpeg is not installed" otherwise; `apt install
ffmpeg`). Without ffmpeg, make the GIF with `tui-test record` instead.

```text
Output "demo.gif"
Set Width 800
Set Height 300
Type "myapp --help"
Enter
Sleep 1s
Screenshot "demo.png"
```

Quote paths in tapes. Tapes run real commands in a shell without a sandbox: run only tapes you
trust, with test data. Run: `vhs demo.tape`.
