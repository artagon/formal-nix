{ pkgs, hardening }:

pkgs.mkShell {
  name = "sample-shell";
  env = hardening.elanEnv;
}
