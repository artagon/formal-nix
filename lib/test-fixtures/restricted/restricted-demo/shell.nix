{
  pkgs,
  hardening,
  restricted,
}:

pkgs.mkShell {
  name = "restricted-demo-shell";
  packages = [ restricted.restricted-demo ];
  env = hardening.elanEnv;
}
