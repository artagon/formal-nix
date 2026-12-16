{
  pkgs,
  devShells,
  formalPackages,
  hardening,
}:

pkgs.mkShell {
  name = "formal-nix-tlaplus-proof";

  inputsFrom = [ devShells.tlaplus ];

  packages = [
    formalPackages.tlaps
    formalPackages.tlapm-mcp
  ];

  env = hardening.tlaplusEnv // {
    FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
  };
}
