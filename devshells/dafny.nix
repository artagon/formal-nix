{
  pkgs,
  formalPackages,
  hardening,
}:

pkgs.mkShell {
  name = "formal-nix-dafny";
  packages = [
    formalPackages.dafny
    formalPackages.z3_4_16
    pkgs.dotnetCorePackages.sdk_10_0
    formalPackages.tree-sitter-dafny
    formalPackages.formal-ast-grep-config
    pkgs.ast-grep
    pkgs.tree-sitter
  ];
  env = hardening.dotnetEnv // {
    FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
  };
}
