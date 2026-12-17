# About — Artagon Formal Nix (`artagon/formal-nix`)

## Overview

`artagon/formal-nix` is a multi-system Nix flake delivering reproducible, hardened formal verification toolchains, local-first MCP servers, Tree-sitter structural audit grammars, development shells, starter templates, and offline sandbox checks across `aarch64-darwin`, `aarch64-linux`, and `x86_64-linux`.

Full usage examples, flake structure conventions, and overlay snippets live in [`README.md`](README.md).

## Design Guarantees

- **Strict unrestricted vs. restricted boundary**: All 19 packages in `packages.<system>.*`, all 8 shells in `devShells.<system>.*`, and all 10 checks in `checks.<system>.*` are evaluated with `allowUnfree = false` and carry free open-source licenses. Projects with non-ML-training license riders (`lhl`, `proofcert`, `code-proof`, `code-proof-shell`) are isolated strictly under `legacyPackages.<system>.restricted.*`, excluded from default `nix flake check`, audited out of every non-restricted devShell via `exportReferencesGraph`, and blocked from binary cache publishing.
- **Offline-first, telemetry-off, fail-closed wrappers**:
  - TLA+ (`tlaplus`), Apalache (`apalache`), and TLAPS SANY (`tlaps`) embed patched `ExecutionStatisticsCollector` bytecode requiring explicit `TLAPLUS_ENABLE_STATS=1` opt-in, verified with a JEP 418 DNS-spy (`0` DNS lookups, zero `$HOME/.tlaplus`).
  - `apalache-mc server` fails closed (`exit 2`) unless `APALACHE_ALLOW_WILDCARD_BIND=1`.
  - `tlapm --parser SANY` fails closed (`exit 2`) on paths containing whitespace, leading `-`, or shell metacharacters.
  - `dafny` pins Z3 4.16.0 with fail-closed `exit 2` enforcement, `.NET` telemetry disabled, and read-only store LSP log redirection.
  - `lean-lsp-mcp` disables remote search tools by default and enforces loopback-only `--host` binding; `lean-probe` disables automatic REPL downloads and blocks self-updaters (`exit 2`); `elan` shells set `ELAN_GITHUB_TOKEN_SOURCE=none`.
  - `formal-ast-grep-config` requires explicit per-invocation `--custom-languages allow` (never persistent auto-trust).
- **Zero live dotfile or `$HOME` mutation**: DevShells declare declarative `env` blocks with zero mutating `shellHook` actions; sandbox checks assert zero unexpected `$HOME` writes.
- **Convention-driven auto-discovery**: [`lib/discover.nix`](lib/discover.nix) auto-discovers `pkgs/`, `devshells/`, `checks/`, `templates/`, and `restricted/` without editing `flake.nix` or `flake.lock`.

## Output Inventory

| Category | Count | Flake Outputs |
| :--- | ---: | :--- |
| Unrestricted Packages | **19** | `packages.<system>.{apalache,dafny,formal-ast-grep-config,lean-lsp-mcp,lean-probe,manyan,quint,tla-rs,tlaplus,tlaplus-tlx,tlapm-mcp,tlaps,tlauc,tree-sitter-dafny,tree-sitter-lean,tree-sitter-quint,tree-sitter-tlaplus,tree-sitter-tlaplus-cfg,z3_4_16}` |
| Non-Restricted DevShells | **8** | `devShells.<system>.{default,formal,dafny,dafny-full,lean,lean-hermetic,tlaplus,tlaplus-proof}` |
| Starter Templates | **4** | `templates.{dafny,lean-lake,tlaplus,formal-all}` |
| Offline Sandbox Checks | **10** | `checks.<system>.{dafny,flake-structure,lean,lean-mcp,quint-ir,templates,tla-jvm,tla-native,tla-proof,tree-sitter-ast-grep}` |
| Restricted Opt-In Entries | **4** | `legacyPackages.<system>.restricted.{lhl,proofcert,code-proof,code-proof-shell}` (`proofcert` is `x86_64-linux` only) |

## Capability Domains

1. **Dafny & Frozen SMT** (`2` packages, `2` shells, `1` template, `1` check) — `.NET 10` Dafny 4.11+ pinned to Z3 4.16.0 (`dafny`, `z3_4_16`), tiered `dafny` / `dafny-full` shells, and `templates#dafny`.
2. **Lean 4 Dual-Lane & MCP** (`2` packages, `2` shells, `1` template, `2` checks) — Hardened `lean-lsp-mcp` and `lean-probe` paired with interactive `elan` (`lean`) and offline nixpkgs (`lean-hermetic`) shells plus `templates#lean-lake`.
3. **Native & JVM TLA+, Symbolic SMT & Quint** (`7` packages, `1` shell, `1` template, `3` checks) — Native Rust/C11 checkers (`manyan`, `tla-rs`, `tlaplus-tlx`, `tlauc`), telemetry-patched `tlaplus` (`tlc`, `tlasany`, `pcal`, `tlatex`, `tlarepl`, `tlafmt-java`), hardened `apalache`, and `quint` wired to offline Apalache JSON IR (`tlaplus` shell, `templates#tlaplus`).
4. **TLA+ Proof System & MCP** (`2` packages, `1` shell, `1` check) — `tlaps` (`tlapm`, `tlapm_lsp`, `translate`) with bundled provers and `tlapm-mcp` stdio MCP server (`tlaplus-proof` shell).
5. **Structural AST Parsing & Anti-Cheat Auditing** (`6` packages, wired into all `8` non-restricted shells, `1` check) — Tree-sitter grammars for TLA+, TLA+ `.cfg`, Quint, Lean 4, and Dafny plus `formal-ast-grep-config` exported via `FORMAL_AST_GREP_CONFIG`.
6. **Unified Formal Workspace & Cross-Language Templates** (`2` shells, `1` template, `2` checks) — `formal` (and `default` alias) combining all 19 unrestricted packages, `templates#formal-all`, `checks.flake-structure`, and `checks.templates`.
7. **Opt-In Restricted Verification Suites** (`4` legacy entries) — `lhl`, `proofcert` (`x86_64-linux` only), `code-proof`, and `code-proof-shell` isolated under `legacyPackages.<system>.restricted.*`.

## Supported Platforms & CI

- Native GitHub Actions CI (`.github/workflows/check.yml`) runs `nix flake metadata`, `nix flake show --all-systems`, and `nix flake check --print-build-logs` on `aarch64-darwin` (`macos-26`), `aarch64-linux` (`ubuntu-24.04-arm`), and `x86_64-linux` (`ubuntu-24.04`).
- Trusted `main`-only cache publishing (`.github/workflows/cache.yml`) pushes audited unrestricted closures to Cachix (`artagon-formal`) after verifying zero restricted store paths.
