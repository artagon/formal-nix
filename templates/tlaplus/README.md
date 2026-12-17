# TLA+ & Quint Starter Template (`artagon/formal-nix#tlaplus`)

Minimal TLA+ and Quint specification project wired to `artagon/formal-nix` with hardened, telemetry-off toolchains (`manyan`, `tlx`, `tla`, `tla-mcp`, `tlauc`, `tlc`, `tlasany`, `apalache-mc`, `quint`, Tree-sitter grammars, and `ast-grep`).

## Quick Start

```bash
nix develop

# Native TLA+ checkers
manyan -lint Counter.tla
manyan -config Counter.cfg Counter.tla
tlx check Counter.tla -config Counter.cfg
tla Counter.tla --validate

# JVM TLA+ & symbolic SMT checking
tlasany Counter.tla
tlc -workers 1 -config Counter.cfg Counter.tla
apalache-mc check --length=4 --inv=InRange Counter.tla

# Quint typechecking & simulation
quint typecheck Counter.qnt
quint run --main=Counter --max-samples=10 --max-steps=5 --invariant=inv Counter.qnt
```

For machine-checked TLA+ proofs (`tlapm`, `tlapm_lsp`, `tlapm-mcp`), enter the proof shell:

```bash
nix develop .#proof
```

## Structural Audit

```bash
ast-grep scan --config "$FORMAL_AST_GREP_CONFIG" --custom-languages allow --rule <rules.yml> Counter.tla Counter.cfg Counter.qnt
```
