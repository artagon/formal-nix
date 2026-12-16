{
  lib,
  rustPlatform,
  fetchCrate,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "tlauc";
  version = "1.1.0";

  src = fetchCrate {
    pname = "tlauc";
    version = finalAttrs.version;
    hash = "sha256-ktpbNEpwr3DZtB9e0lspezcyIFzoVH9OCojvkT1NF+s=";
  };

  postPatch = ''
    # Remove stray prebuilt Linux archive bundled in upstream crate tarball.
    rm -f tlauc-linux.tar.gz
  '';

  cargoLock.lockFile = ./Cargo.lock;

  # Upstream crate excludes the tests/ directory; roundtrip tests live in checks/tla-native.nix.
  doCheck = false;

  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/tlauc/LICENSE"
  '';

  meta = {
    description = "Rewrites TLA+ specifications between ASCII and Unicode symbol representations";
    homepage = "https://github.com/tlaplus-community/tlauc";
    license = lib.licenses.mit;
    mainProgram = "tlauc";
    platforms = lib.platforms.unix;
  };
})
