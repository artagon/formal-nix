# Artagon Formal Nix

Multi-system Nix flake for Artagon formal verification toolchains, hardened wrappers, checks, development shells, and project templates.

This repository is the dedicated formal-verification companion to [`artagon/artagon-nix`](https://github.com/artagon/artagon-nix) (lightweight general-purpose language templates). Heavy formal toolchains, proof checkers, solvers, and binary caching live here so `artagon-nix` remains small and fast.

## Supported Systems

| Nix System | GitHub Actions Runner | Status |
| :--- | :--- | :--- |
| `aarch64-darwin` | `macos-26` | Supported (native) |
| `aarch64-linux` | `ubuntu-24.04-arm` | Supported (native) |
| `x86_64-linux` | `ubuntu-24.04` | Supported (native) |

## Repository Structure & Auto-Discovery

`flake.nix` delegates output discovery to [`lib/discover.nix`](lib/discover.nix). New packages, shells, checks, templates, and restricted packages are discovered automatically from directory layout without editing `flake.nix` or `flake.lock`. Hidden files and `.gitkeep` placeholders are ignored.

| Directory | Convention | Flake Output | Notes |
| :--- | :--- | :--- | :--- |
| `pkgs/` | `pkgs/<name>/default.nix` | `packages.<system>.<name>` and `overlays.default` | Unrestricted free SPDX packages only; filtered by `meta.platforms`. |
| `devshells/` | `devshells/<name>.nix` | `devShells.<system>.<name>` | Fixed-point `devShells` scope allows shells to extend sibling shells. |
| `checks/` | `checks/<name>.nix` | `checks.<system>.<name>` | Evaluated and built by `nix flake check`. |
| `templates/` | `templates/<name>/flake.nix` | `templates.<name>` | Reads `description` lazily from `meta.nix` or `flake.nix`. |
| `restricted/` | `restricted/<name>/default.nix` (+ optional `shell.nix`) | `legacyPackages.<system>.restricted.<name>` | Opt-in only; never in `packages.<system>`, `overlays.default`, or default `nix flake check`. |
| `lib/` | `lib/discover.nix`, `lib/hardening.nix` | `lib.{discover,hardening,supportedSystems}` | Shared auto-discovery helpers and hardening constants. |

### Upfront Flake Inputs

`flake.nix` pins shared inputs upfront to avoid `flake.lock` contention across parallel package additions:

- `nixpkgs`: `github:NixOS/nixpkgs/nixos-unstable`
- `lean4-nix`: `github:lenianiva/lean4-nix` (with `inputs.nixpkgs.follows = "nixpkgs"`) for pinned binary Lean 4 toolchains alongside `pkgs.elan` and `pkgs.leanPackages`.

## Unrestricted vs. Restricted Package Policy

`formal-nix` enforces a strict boundary between free open-source toolchains and restricted-license software:

1. **Unrestricted `packages.<system>` and `overlays.default`:**
   - Evaluated with `config.allowUnfree = false`.
   - Every package must declare free license metadata (`lib/hardening.nix` rejects `meta.license.free == false` or `meta.unfree == true`).
   - Platform-specific packages are filtered via `lib.meta.availableOn` so `nix flake check` and `nix flake show --all-systems` remain green across all three supported systems.
2. **Restricted `legacyPackages.<system>.restricted` (opt-in only):**
   - Reserved for upstream projects carrying non-SPDX or restricted license riders (for example, non-ML-training/evaluation riders on `lhl`, `proofcert`, `code-proof`, and `code-proof-shell`).
   - Evaluated lazily through a dedicated `restrictedPkgs` instance that keeps `allowUnfree = false` globally and enables only an explicit per-package `allowUnfreePredicate` allowlist.
   - Never exposed under `packages.<system>`, `overlays.default`, `devShells.<system>`, or `checks.<system>`, and never evaluated by default `nix flake check`.
   - Platform-restricted entries (such as `x86_64-linux`-only `proofcert`) remain addressable under `legacyPackages.<system>.restricted` so unsupported hosts fail with an explicit platform error when built.

## Hardening Defaults

Shared security and offline hygiene defaults live in [`lib/hardening.nix`](lib/hardening.nix):

- `ELAN_GITHUB_TOKEN_SOURCE = "none"` (`elanEnv`): prevents `elan` (v4.4+) from invoking `gh auth token` implicitly for non-default origins.
- `dotnetEnv`: sets `DOTNET_CLI_TELEMETRY_OPTOUT=1` and `DOTNET_NOLOGO=1`.
- `leanLspRemoteTools` and `leanLspEnv`: canonical default exclusions and `LEAN_LOOGLE_LOCAL_ONLY=true` for offline-by-default Lean MCP wrappers.
- `tlaplusTelemetryOptInVar = "TLAPLUS_ENABLE_STATS"`: gates patched TLA+ execution statistics behind explicit opt-in.
- `dafnyZ3Version = "4.16.0"`: pins Dafny's required Z3 version.

## Binary Cache Architecture

Planned binary cache publishing (Cachix/Attic `artagon-formal`, configured in `.github/workflows/cache.yml`) follows two strict rules:

1. **Trusted `main` builds only:** Cache push credentials run exclusively on protected `main` builds, never on untrusted pull requests.
2. **Unrestricted closures only:** Cache publishing builds and pushes only `packages.<system>` and unrestricted `checks.<system>` outputs. Closures under `legacyPackages.<system>.restricted` are explicitly excluded and are never pushed to any public binary cache.

## Usage

### Verify the Flake Locally

```bash
nix flake show --all-systems
nix flake check --print-build-logs
```

### Consume the Overlay

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    formal-nix = {
      url = "github:artagon/formal-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, formal-nix, ... }:
    let
      pkgs = import nixpkgs {
        system = "aarch64-darwin";
        overlays = [ formal-nix.overlays.default ];
      };
    in {
      # Access unrestricted formal packages directly from `pkgs`
    };
}
```

### Format Nix Files

```bash
nix fmt
```

## Related Repositories

- [`artagon/artagon-nix`](https://github.com/artagon/artagon-nix) — Lightweight language flake templates (`c`, `cpp`, `java`, `rust`)
- [`artagon/homebrew-formal`](https://github.com/artagon/homebrew-formal) — Homebrew tap for formal verification toolchains and TLA+ MCP servers
- [`artagon/homebrew-aitools`](https://github.com/artagon/homebrew-aitools) — Homebrew tap for Lean MCP servers and OpenAPM 4-harness formal verification agent plugins

## License

MIT License. See [LICENSE](LICENSE).
