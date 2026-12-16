{
  pkgs,
  hardening,
  formalPackages,
}:

pkgs.mkShell {
  name = "formal-nix-lean-shell";

  packages = [
    pkgs.elan
    pkgs.git
    pkgs.cacert
    pkgs.jq
    pkgs.ripgrep
    formalPackages.lean-lsp-mcp
    formalPackages.lean-probe
    formalPackages.tree-sitter-lean
    formalPackages.formal-ast-grep-config
    pkgs.ast-grep
    pkgs.tree-sitter
  ];

  env = hardening.elanEnv // {
    FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
  };
}
