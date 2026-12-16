{
  pkgs,
  devShells,
  formalPackages,
  hardening,
}:

pkgs.mkShell {
  name = "formal-nix-formal";

  inputsFrom = [
    devShells.dafny
    devShells.lean
    devShells.tlaplus-proof
  ];

  env =
    hardening.dotnetEnv
    // hardening.elanEnv
    // hardening.tlaplusEnv
    // {
      FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
    };
}
