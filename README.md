# Artagon Formal Nix

Multi-system Nix flake for Artagon formal verification toolchains, hardened wrappers, offline verification checks, development shells, and project starter templates.

This repository is the dedicated formal-verification companion to [`artagon/artagon-nix`](https://github.com/artagon/artagon-nix) (lightweight general-purpose language templates). Heavy formal toolchains, proof checkers, SMT solvers, Tree-sitter grammars, and binary caching live here so `artagon-nix` stays small and fast.

## Supported Systems

| Nix System | GitHub Actions Runner | Status |
| :--- | :--- | :--- |
| `aarch64-darwin` | `macos-26` | Supported (native) |
| `aarch64-linux` | `ubuntu-24.04-arm` | Supported (native) |
| `x86_64-linux` | `ubuntu-24.04` | Supported (native) |

## Quick Start

### Enter a Development Shell

```bash
# Unified non-restricted formal shell (alias: default)
nix develop github:artagon/formal-nix
nix develop github:artagon/formal-nix#formal

# Domain-specific shells
nix develop github:artagon/formal-nix#dafny
nix develop github:artagon/formal-nix#dafny-full
nix develop github:artagon/formal-nix#lean
nix develop github:artagon/formal-nix#lean-hermetic
nix develop github:artagon/formal-nix#tlaplus
nix develop github:artagon/formal-nix#tlaplus-proof
```

### Initialize a Starter Project from a Template

```bash
nix flake init -t github:artagon/formal-nix#dafny
nix flake init -t github:artagon/formal-nix#lean-lake
nix flake init -t github:artagon/formal-nix#tlaplus
nix flake init -t github:artagon/formal-nix#formal-all
```

### Verify the Flake Locally

```bash
nix flake show --all-systems
nix flake check --print-build-logs
nix fmt -- --ci
```

## Package Catalog (19 Unrestricted Packages)

All 19 packages under `packages.<system>.*` and `overlays.default` carry free open-source licenses and support `aarch64-darwin`, `aarch64-linux`, and `x86_64-linux`.

| Package | Domain | Version | License | Binaries / Outputs | Summary |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `dafny` | Dafny & SMT | `4.11.1-unstable-2026-12-16` | `MIT` | `dafny` | Verification-aware language (.NET 10, pinned Z3 4.16.0, fail-closed solver wrapper, read-only store LSP log redirect) |
| `z3_4_16` | Dafny & SMT | `4.16.0` | `MIT` | `z3` | Z3 theorem prover and SMT solver frozen at 4.16.0 for Dafny |
| `lean-lsp-mcp` | Lean 4 MCP | `0.33.0` | `MIT` | `lean-lsp-mcp` | Hardened local-first MCP server for Lean 4 via LSP (remote search disabled by default, loopback-only guard) |
| `lean-probe` | Lean 4 MCP | `0.4.0` | `MIT` | `lean-probe` | Hardened offline-first Lean 4 proof feedback CLI and warm-REPL stdio MCP server (auto REPL download & self-updates blocked) |
| `manyan` | TLA+ Native | `0.29.2` | `MIT` | `manyan` | Fast C11 TLA+ model checker compatible with TLC and Apalache symbolic/typecheck modes |
| `tla-rs` | TLA+ Native | `0.24.12` | `MIT OR Apache-2.0` | `tla`, `tla-mcp` | Native Rust TLA+ model checker and zero-network stdio MCP server with mandatory exploration budgets |
| `tlaplus-tlx` | TLA+ Native | `0.3.1` | `MIT` | `tlx` | Compiled native Rust TLA+ model checker with Cranelift JIT and Lean-certified state reductions |
| `tlauc` | TLA+ Native | `1.1.0` | `MIT` | `tlauc` | Rewrites TLA+ specifications between ASCII and Unicode symbol representations |
| `tlaplus` | TLA+ JVM & Quint | `2026.12.16.022133` | `MIT` | `tlc`, `tlasany`, `pcal`, `tlatex`, `tlarepl`, `tlafmt-java` | TLA+ tools with `CommunityModules-deps.jar` (`202612160103`) and telemetry patched off by default |
| `apalache` | TLA+ JVM & Quint | `0.63.0` | `Apache-2.0` | `apalache-mc` | Symbolic TLA+ model checker with bundled Z3/cvc5, patched telemetry bytecode, and fail-closed gRPC server guard |
| `quint` | TLA+ JVM & Quint | `0.33.1` | `Apache-2.0` | `quint` | Formal specification language with TLA+ semantics wired to hardened Apalache 0.63.0 |
| `tlaps` | TLA+ Proof | `1.6.0-pre.20261216` | `BSD-2-Clause` / `MIT` / `BSD-3-Clause` / `LGPL-2.1-or-later` | `tlapm`, `tlapm_lsp`, `translate` | TLA+ Proof System with bundled Isabelle2025/PolyML/Z3/Zenon/LS4 backends, patched SANY bytecode, and SANY path guard |
| `tlapm-mcp` | TLA+ Proof | `0.0.2` | `MIT` | `tlapm-mcp` | Local stdio MCP server for TLAPS TLA+ proof checking and strict proving |
| `tree-sitter-tlaplus` | Structural AST | `1.5.0` | `MIT` | `lib/libtree-sitter-tlaplus.*`, `parser`, `queries` | Tree-sitter grammar for TLA+ and PlusCal with scanner UB fixes |
| `tree-sitter-tlaplus-cfg` | Structural AST | `0.1.0-20260215` | `BSD-3-Clause` | `lib/libtree-sitter-tlaplus-cfg.*`, `parser` | Tree-sitter grammar for TLA+ TLC configuration (`.cfg`) files |
| `tree-sitter-quint` | Structural AST | `0.34.0` | `Apache-2.0` | `lib/libtree-sitter-quint.*`, `parser`, `queries` | Tree-sitter ABI 15 grammar for Quint |
| `tree-sitter-lean` | Structural AST | `0.2.0-20261201` | `MIT` | `lib/libtree-sitter-lean.*`, `parser`, `queries` | Tree-sitter ABI 15 grammar for Lean 4 |
| `tree-sitter-dafny` | Structural AST | `0.1.0-20260630` | `MIT` | `lib/libtree-sitter-dafny.*`, `parser`, `queries` | Tree-sitter grammar for Dafny |
| `formal-ast-grep-config` | Structural AST | `0.1.0` | `MIT` | `formal-ast-grep-config`, `share/formal-ast-grep/sgconfig.yml` | Pre-wired `ast-grep` `customLanguages` config and JSON inventory for all 5 formal grammars |

## Development Shells (8 Non-Restricted Shells)

Every non-restricted shell exports `FORMAL_AST_GREP_CONFIG` pointing to `formal-ast-grep-config`'s `sgconfig.yml`, performs zero `$HOME` mutations on entry, and is continuously audited to contain **zero** `legacyPackages.<system>.restricted.*` paths in its transitive closure.

| Shell (`devShells.<system>.*`) | Included Toolchains | Environment Hardening |
| :--- | :--- | :--- |
| `default` | Exact alias of `formal` | Same as `formal` |
| `formal` | Unified shell composing `dafny`, `lean`, and `tlaplus-proof` (all 19 unrestricted packages, `elan`, `.NET 10`, `ast-grep`, `tree-sitter`) | `DOTNET_CLI_TELEMETRY_OPTOUT=1`, `DOTNET_NOLOGO=1`, `ELAN_GITHUB_TOKEN_SOURCE=none`, `TLAPLUS_ENABLE_STATS=0`, `FORMAL_AST_GREP_CONFIG` |
| `dafny` | `dafny`, `z3_4_16`, `dotnetCorePackages.sdk_10_0`, `tree-sitter-dafny`, `formal-ast-grep-config`, `ast-grep`, `tree-sitter` | `DOTNET_CLI_TELEMETRY_OPTOUT=1`, `DOTNET_NOLOGO=1`, `FORMAL_AST_GREP_CONFIG` |
| `dafny-full` | Extends `dafny` with `jdk`, `nodejs`, `go`, `python3`, `rustc`, `cargo` for polyglot Dafny code generation | `DOTNET_CLI_TELEMETRY_OPTOUT=1`, `DOTNET_NOLOGO=1`, `FORMAL_AST_GREP_CONFIG` |
| `lean` | Interactive Lean 4 lane: `elan`, `lean-lsp-mcp`, `lean-probe`, `tree-sitter-lean`, `formal-ast-grep-config`, `ast-grep`, `tree-sitter`, `git`, `cacert`, `jq`, `ripgrep` | `ELAN_GITHUB_TOKEN_SOURCE=none`, `FORMAL_AST_GREP_CONFIG` |
| `lean-hermetic` | Strictly offline Lean 4 lane: pinned `pkgs.leanPackages.lean4` (`4.35.0`), `lean-lsp-mcp`, `lean-probe`, `tree-sitter-lean`, `formal-ast-grep-config`, `ast-grep`, `tree-sitter`, `git`, `jq`, `ripgrep` | `ELAN_GITHUB_TOKEN_SOURCE=none`, `LAKE_NO_CACHE=1`, `RESERVOIR_API_URL=""`, `FORMAL_AST_GREP_CONFIG` |
| `tlaplus` | Non-proof TLA+ & Quint lane: `manyan`, `tla-rs`, `tlaplus-tlx`, `tlauc`, `tlaplus`, `apalache`, `quint`, `tree-sitter-{tlaplus,tlaplus-cfg,quint}`, `formal-ast-grep-config`, `ast-grep`, `tree-sitter` | `TLAPLUS_ENABLE_STATS=0`, `FORMAL_AST_GREP_CONFIG` |
| `tlaplus-proof` | Extends `tlaplus` with `tlaps` (`tlapm`, `tlapm_lsp`, `translate`) and `tlapm-mcp` | `TLAPLUS_ENABLE_STATS=0`, `FORMAL_AST_GREP_CONFIG` |

Use `ast-grep` with explicit per-invocation opt-in (never auto-trust):

```bash
ast-grep scan --config "$FORMAL_AST_GREP_CONFIG" --custom-languages allow --rule <rules.yml> .
```

## Starter Templates (4 Templates)

| Template | Init Command | Default Shell (+ Secondary) | Starter Specs |
| :--- | :--- | :--- | :--- |
| `dafny` | `nix flake init -t github:artagon/formal-nix#dafny` | `dafny` (`full` -> `dafny-full`) | `Counter.dfy` (`dafny verify` + `dafny audit`) |
| `lean-lake` | `nix flake init -t github:artagon/formal-nix#lean-lake` | `lean` (`hermetic` -> `lean-hermetic`) | `lakefile.toml`, `lean-toolchain`, `Spec.lean`, `Main.lean` (zero `sorry`) |
| `tlaplus` | `nix flake init -t github:artagon/formal-nix#tlaplus` | `tlaplus` (`proof` -> `tlaplus-proof`) | `Counter.tla`, `Counter.cfg`, `Counter.qnt` (`manyan`, `tlx`, `tla`, `tlc`, `apalache-mc`, `quint`) |
| `formal-all` | `nix flake init -t github:artagon/formal-nix#formal-all` | `formal` | `Counter.dfy`, `Counter.tla`, `Counter.cfg`, `Spec.lean` |

## Offline Verification Checks (10 Checks)

Every check under `checks.<system>.*` executes strictly offline inside the Nix sandbox via `nix flake check`:

| Check | Coverage |
| :--- | :--- |
| `flake-structure` | Auto-discovery, hidden-file filtering, free-license & restricted-isolation invariants, synthetic fixture roundtrips |
| `dafny` | Frozen Z3 4.16.0 pin, `dafny verify` + `dafny audit`, hostile PATH resistance, exit-2 missing-pin guard, LSP read-only store test |
| `lean` | Offline `buildLakePackage` dependency build, `lake build`, `lake env leanchecker --fresh`, `ELAN_GITHUB_TOKEN_SOURCE=none` |
| `lean-mcp` | `lean-lsp-mcp` remote-search block & loopback guard, `lean-probe` self-update block & missing-REPL fail-closed behavior, stdio MCP roundtrips |
| `tla-native` | `manyan` (`-lint`, BFS, `-symbolic`), `tlx check`, `tlauc` ASCII/Unicode roundtrip, `tla --validate`, `tla-mcp` stdio JSON-RPC & mandatory budgets |
| `tla-jvm` | JEP 418 offline DNS-spy (`0` DNS hits), `tlasany`, `tlc` + `CommunityModules`, `tlarepl`, `tlafmt-java`, `apalache-mc` fail-closed server & solver linkage audit, `ExecutionStatisticsCollector` `ENABLED=false` |
| `quint-ir` | `quint typecheck` + `quint run`, hardened Apalache wiring, fail-closed `quint verify`, offline Quint JSON IR -> Apalache verification |
| `tla-proof` | `tlapm --config`, offline theorem proving, fail-closed `--parser SANY` path/metachar guard, patched SANY DNS-spy probe, `tlapm_lsp --stdio` & `tlapm-mcp` live JSON-RPC |
| `tree-sitter-ast-grep` | All 5 grammar layouts & `tree-sitter parse`, `formal-ast-grep-config` CLI/JSON inventory, fail-closed `ast-grep`, anti-cheat positive/negative suites across all 5 languages |
| `templates` | All 4 templates' structure, `nix-instantiate --parse`, cross-system flake evaluation, live offline verification of every starter spec, `ast-grep` zero-finding audit, and transitive `exportReferencesGraph` restricted-closure audit across all 8 non-restricted devShells |

## Restricted Opt-In Namespace (`legacyPackages.<system>.restricted.*`)

Upstream projects carrying non-SPDX or restricted license riders (specifically Apache-2.0 with Non-ML Training/Evaluation Restriction Rider) are strictly isolated under `legacyPackages.<system>.restricted.*`. They are evaluated lazily via a dedicated `restrictedPkgs` instance (`allowUnfree = false` globally with an explicit per-package `allowUnfreePredicate` allowlist), are **never** exposed in `packages.<system>`, `overlays.default`, `devShells.<system>`, or `checks.<system>`, and are **never** pushed to any public binary cache.

| Entry | Platforms | Summary |
| :--- | :--- | :--- |
| `legacyPackages.<system>.restricted.lhl` | `aarch64-darwin`, `aarch64-linux`, `x86_64-linux` | Leanified Hoare Logic (LHL) imperative verification framework and concurrency library (`LHL`, `LHLConc`, `lhl-elab`, `lhl-check`) |
| `legacyPackages.x86_64-linux.restricted.proofcert` | `x86_64-linux` only (explicit error on other hosts) | Lean 4 CompCert 3.17 Csem verifier, SafeCompCert WP calculus, and `csyntax2sexp-rs` |
| `legacyPackages.<system>.restricted.code-proof` | `aarch64-darwin`, `aarch64-linux`, `x86_64-linux` | Passively staged upstream `code-proof` assets (never runs mutating `install.sh` or `preflight.sh`) |
| `legacyPackages.<system>.restricted.code-proof-shell` | `aarch64-darwin`, `aarch64-linux`, `x86_64-linux` | Opt-in interactive shell exposing `CODE_PROOF_SHARE`, `elan`, `lean-lsp-mcp`, and `lean-probe` |

Example opt-in invocation:

```bash
nix develop github:artagon/formal-nix#legacyPackages.$(nix eval --raw --impure --expr builtins.currentSystem).restricted.code-proof-shell
```

## Repository Structure & Auto-Discovery

`flake.nix` delegates output discovery to [`lib/discover.nix`](lib/discover.nix). New packages, shells, checks, templates, and restricted packages are discovered automatically from directory layout without editing `flake.nix` or `flake.lock`. Hidden files and `.gitkeep` placeholders are ignored.

| Directory | Convention | Flake Output | Notes |
| :--- | :--- | :--- | :--- |
| `pkgs/` | `pkgs/<name>/default.nix` | `packages.<system>.<name>` and `overlays.default` | Unrestricted free SPDX packages only; filtered by `meta.platforms`. |
| `devshells/` | `devshells/<name>.nix` | `devShells.<system>.<name>` | Fixed-point `devShells` scope allows shells to compose or extend sibling shells. |
| `checks/` | `checks/<name>.nix` | `checks.<system>.<name>` | Evaluated and built offline by `nix flake check`. |
| `templates/` | `templates/<name>/flake.nix` | `templates.<name>` | Reads `description` lazily from `meta.nix` or `flake.nix`. |
| `restricted/` | `restricted/<name>/default.nix` (+ optional `shell.nix`) | `legacyPackages.<system>.restricted.<name>` | Opt-in only; never in `packages.<system>`, `overlays.default`, `devShells.<system>`, or default `nix flake check`. |
| `lib/` | `lib/discover.nix`, `lib/hardening.nix` | `lib.{discover,hardening,supportedSystems}` | Shared auto-discovery helpers and hardening constants. |

### Upfront Flake Inputs

- `nixpkgs`: `github:NixOS/nixpkgs/nixos-unstable`
- `lean4-nix`: `github:lenianiva/lean4-nix` (with `inputs.nixpkgs.follows = "nixpkgs"`) for pinned binary Lean 4 toolchains alongside `pkgs.elan` and `pkgs.leanPackages`.

## Hardening Defaults

Shared security and offline hygiene defaults live in [`lib/hardening.nix`](lib/hardening.nix):

- `ELAN_GITHUB_TOKEN_SOURCE = "none"` (`elanEnv`): prevents `elan` (v4.4+) from invoking `gh auth token` implicitly for non-default origins.
- `dotnetEnv`: sets `DOTNET_CLI_TELEMETRY_OPTOUT=1` and `DOTNET_NOLOGO=1`.
- `leanLspRemoteTools` and `leanLspEnv`: canonical default exclusions and `LEAN_LOOGLE_LOCAL_ONLY=true` for offline-by-default Lean MCP wrappers.
- `tlaplusTelemetryOptInVar = "TLAPLUS_ENABLE_STATS"` and `tlaplusEnv` (`TLAPLUS_ENABLE_STATS=0`): gates patched TLA+/Apalache/TLAPS execution statistics behind explicit opt-in.
- `dafnyZ3Version = "4.16.0"`: pins Dafny's required Z3 version.

## Binary Cache Architecture

Binary cache publishing (`.github/workflows/cache.yml`, Cachix `artagon-formal`) enforces two strict rules:

1. **Trusted `main` builds only:** Cache push credentials run exclusively on protected `main` builds, never on untrusted pull requests.
2. **Audited unrestricted closures only:** Cache publishing builds only `packages.<system>`, `devShells.<system>`, and `checks.<system>`, inspects the full recursive `nix path-info` closure, and aborts if any `legacyPackages.<system>.restricted` store path or package name appears before calling `cachix push`.

## Consume the Overlay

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
      # Access all 19 unrestricted formal packages directly from `pkgs`
    };
}
```

## Related Repositories

- [`artagon/artagon-nix`](https://github.com/artagon/artagon-nix) — Lightweight language flake templates (`c`, `cpp`, `java`, `rust`)
- [`artagon/homebrew-formal`](https://github.com/artagon/homebrew-formal) — Homebrew tap for formal verification toolchains and TLA+ MCP servers
- [`artagon/homebrew-aitools`](https://github.com/artagon/homebrew-aitools) — Homebrew tap for Lean MCP servers and OpenAPM 4-harness formal verification agent plugins

See [`ABOUT.md`](ABOUT.md) for architecture guarantees and capability inventory.

## License

MIT License. See [LICENSE](LICENSE).
