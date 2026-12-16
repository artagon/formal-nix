{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "tlaplus-tlx";
  version = "0.3.1";

  src = fetchFromGitHub {
    owner = "tlaplus-x";
    repo = "tlx";
    tag = "v${finalAttrs.version}";
    hash = "sha256-54jkvaFmIWm+T54fKKpyEbovS4cpBDpJTKld0hcOH5M=";
  };

  cargoLock.lockFile = ./Cargo.lock;

  cargoBuildFlags = [
    "-p"
    "tlx"
    "--bin"
    "tlx"
  ];

  # End-to-end verification lives in checks/tla-native.nix.
  doCheck = false;

  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/tlaplus-tlx/LICENSE"
  '';

  meta = {
    description = "Compiled native Rust TLA+ model checker with Cranelift JIT and Lean-certified state reductions";
    homepage = "https://github.com/tlaplus-x/tlx";
    license = lib.licenses.mit;
    mainProgram = "tlx";
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
