{
  pkgs,
  devShells,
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
  env = hardening.dotnetEnv;
}
