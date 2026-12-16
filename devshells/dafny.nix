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
  ];
  env = hardening.dotnetEnv;
}
