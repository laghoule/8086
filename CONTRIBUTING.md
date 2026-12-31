# Contributing

## Validation

Run the project checks from the repository root:

```sh
zig fmt --check build.zig src/*.zig
zig build test --summary all
zig build --summary all
```

For workflow changes, also run:

```sh
actionlint .github/workflows/ci.yml
```

## CI and release builds

`.github/workflows/ci.yml` runs the tests on Ubuntu, Windows, and macOS, then
cross-compiles `monitor` in `ReleaseSafe` mode for Linux and Windows on both
`x86_64` and `aarch64`, and for macOS on `aarch64` only. Linux binaries use
the static `musl` ABI.

Pushes of tags matching `v*` publish the five binaries, `SHA256SUMS`, and
GitHub build-provenance attestations. The workflow pins every action to a
full commit SHA, disables credential persistence during checkout, uses
least-privilege permissions, and verifies the official Zig 0.17.1 archive
against its published SHA-256 before use. Release artifacts use
`ReleaseSafe`, so the CPU core's runtime assertions remain active; callers
building with `ReleaseFast` must uphold the documented 1 MiB memory contract.

## Verifying release artifacts

```sh
sha256sum --check SHA256SUMS
gh attestation verify monitor-x86_64-linux --repo <owner>/<repo>
```

## Agent conventions

`AGENTS.md` documents the invariants, style rules, and validation workflow for
AI coding agents working in this repository.
