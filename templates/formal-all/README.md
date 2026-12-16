# Unified Formal Verification Starter (`artagon/formal-nix#formal-all`)

Combined Dafny, Lean 4, and TLA+ starter backed by `artagon/formal-nix#formal` (all 19 unrestricted packages, 5 Tree-sitter grammars, and pre-wired `ast-grep` config).

## Quick Start

```bash
nix develop

# Dafny
dafny verify Counter.dfy
dafny audit Counter.dfy

# TLA+
manyan -config Counter.cfg Counter.tla
tlc -workers 1 -config Counter.cfg Counter.tla

# Lean 4
lean Spec.lean
```

## Structural Audit

```bash
ast-grep scan --config "$FORMAL_AST_GREP_CONFIG" --custom-languages allow --rule <rules.yml> .
```
