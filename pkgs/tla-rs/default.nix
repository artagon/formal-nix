{
  lib,
  rustPlatform,
  fetchCrate,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "tla-rs";
  version = "0.24.12";

  src = fetchCrate {
    pname = "tla-checker";
    version = finalAttrs.version;
    hash = "sha256-Kg/IH43TChKLbeaOimYuNevvZgHZiLkrl57kyAnXloA=";
  };

  cargoLock.lockFile = ./Cargo.lock;

  # End-to-end validation and MCP protocol tests live in checks/tla-native.nix.
  doCheck = false;

  postInstall = ''
    install -Dm644 LICENSE-MIT "$out/share/licenses/tla-rs/LICENSE-MIT"
    install -Dm644 LICENSE-APACHE "$out/share/licenses/tla-rs/LICENSE-APACHE"
  '';

  meta = {
    description = "Native Rust TLA+ model checker (tla) and zero-network stdio MCP server (tla-mcp)";
    homepage = "https://github.com/fabracht/tla-rs";
    license = with lib.licenses; [
      mit
      asl20
    ];
    mainProgram = "tla";
    platforms = lib.platforms.unix;
  };
})
