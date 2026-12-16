{
  lib,
  pkgs,
  hardening,
  formalPackages,
  restricted,
}:

pkgs.mkShell {
  name = "code-proof-shell";

  packages = [
    pkgs.elan
    pkgs.python3
    pkgs.git
    pkgs.jq
    formalPackages.lean-lsp-mcp
    formalPackages.lean-probe
    restricted.code-proof
  ];

  # Passive environment only: never auto-run upstream's mutating preflight.sh.
  env = hardening.elanEnv // {
    CODE_PROOF_SHARE = "${restricted.code-proof}/share/code-proof";
  };

  meta = {
    description = "Interactive shell for code-proof workflows with passively staged assets (restricted non-ML-training rider)";
    license = hardening.restrictedLicenses.apache20NoMl;
    platforms = lib.platforms.unix;
  };
}
