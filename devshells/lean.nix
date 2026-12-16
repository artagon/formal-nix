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
  ];

  env = hardening.elanEnv;
}
