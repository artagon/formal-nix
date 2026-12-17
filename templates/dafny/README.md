# Dafny Starter Template (`artagon/formal-nix#dafny`)

Minimal Dafny 4.11+ project wired to `artagon/formal-nix` with frozen Z3 4.16.0, `.NET 10`, `tree-sitter-dafny`, and `ast-grep`.

## Quick Start

```bash
nix develop
dafny verify Counter.dfy
dafny audit Counter.dfy
```

To compile verified Dafny code to Java, JavaScript, Go, Python, or Rust, use the polyglot shell:

```bash
nix develop .#full
```

## Structural Audit

```bash
ast-grep scan --config "$FORMAL_AST_GREP_CONFIG" --custom-languages allow --rule <rules.yml> Counter.dfy
```
