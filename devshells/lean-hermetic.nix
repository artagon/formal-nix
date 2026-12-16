{
  pkgs,
  hardening,
  formalPackages,
}:

pkgs.mkShell {
  name = "formal-nix-lean-hermetic-shell";

  packages = [
    pkgs.leanPackages.lean4
    pkgs.git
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
    LAKE_NO_CACHE = "1";
    RESERVOIR_API_URL = "";
    FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
  };
}
