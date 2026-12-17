{
  pkgs,
  devShells,
  formalPackages,
  hardening,
}:

pkgs.mkShell {
  name = "formal-nix-dafny-full";
  inputsFrom = [ devShells.dafny ];
  packages = [
    pkgs.jdk
    pkgs.nodejs
    pkgs.go
    pkgs.python3
    pkgs.rustc
    pkgs.cargo
  ];
  env = hardening.dotnetEnv // {
    FORMAL_AST_GREP_CONFIG = "${formalPackages.formal-ast-grep-config}/share/formal-ast-grep/sgconfig.yml";
  };
}
