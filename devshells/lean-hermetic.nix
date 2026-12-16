{
  pkgs,
  hardening,
  formalPackages,
}:

pkgs.mkShell {
  name = "formal-nix-lean-hermetic-shell";

  packages = [
    pkgs.leanPackages.lean4
    pkgs.git
    pkgs.jq
    pkgs.ripgrep
    formalPackages.lean-lsp-mcp
    formalPackages.lean-probe
  ];

  env = hardening.elanEnv // {
    LAKE_NO_CACHE = "1";
    RESERVOIR_API_URL = "";
  };
}
