{
  pkgs,
  formalPackages,
  hardening,
}:

pkgs.mkShell {
  name = "formal-nix-tlaplus";

  packages = [
    formalPackages.manyan
    formalPackages.tla-rs
    formalPackages.tlaplus-tlx
    formalPackages.tlauc
    formalPackages.tlaplus
    formalPackages.apalache
    formalPackages.quint
    formalPackages.tree-sitter-tlaplus
    formalPackages.tree-sitter-tlaplus-cfg
    formalPackages.tree-sitter-quint
    formalPackages.formal-ast-grep-config
    pkgs.ast-grep
    pkgs.tree-sitter
  ];

  env = hardening.tlaplusEnv // {
    FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
  };
}
