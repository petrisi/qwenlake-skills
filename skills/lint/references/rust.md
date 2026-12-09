# Rust

Run in the crate (or workspace) folder; cargo checks the whole crate.

```sh
cargo clippy --message-format short
```

- Exit code 0 even with warnings: read the output.
- Is clippy there? Run `cargo clippy --version`. `cargo-clippy` can be on PATH while the component
  is missing ("'cargo-clippy' is not installed for the toolchain").
- Project settings in `clippy.toml` or `[lints]` in `Cargo.toml` are read automatically.

Without clippy, compile errors only: `cargo check --message-format short`.

Formatting: `cargo fmt --check` only reports. Run it when the project's CI does; never run
`cargo fmt` unless the user asks.

## Install (ask the user first)

`rustup component add clippy`
