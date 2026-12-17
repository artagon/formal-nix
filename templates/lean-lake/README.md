# Lean 4 Lake Starter Template (`artagon/formal-nix#lean-lake`)

Minimal Lean 4 Lake project with zero `sorry` and dual development shells from `artagon/formal-nix`:

- `default` (`formal-nix#lean`): interactive `elan` (`ELAN_GITHUB_TOKEN_SOURCE=none`), `lean-lsp-mcp`, `lean-probe`, `tree-sitter-lean`, and `ast-grep`.
- `hermetic` (`formal-nix#lean-hermetic`): pinned nixpkgs `leanPackages.lean4` with `LAKE_NO_CACHE=1` and `RESERVOIR_API_URL=""` for strictly offline builds.

## Quick Start

```bash
# Offline hermetic build and independent kernel check
nix develop .#hermetic
lake build
lake env leanchecker --fresh Spec
```

```bash
# Interactive elan shell respecting lean-toolchain
nix develop
```

## Structural Audit

```bash
ast-grep scan --config "$FORMAL_AST_GREP_CONFIG" --custom-languages allow --rule <rules.yml> Spec.lean Main.lean
```
