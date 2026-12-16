{
  lib,
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "manyan";
  version = "0.29.2";

  src = fetchFromGitHub {
    owner = "soasme";
    repo = "manyan";
    tag = "v${finalAttrs.version}";
    hash = "sha256-+7g8qzy7BedPcdvtAzB1wwkrFFezZ0EHxROjpv4FufI=";
  };

  makeFlags = [
    "CC=${stdenv.cc.targetPrefix}cc"
    "PREFIX=$(out)"
    # Disable PGO training loop so builds remain deterministic and hermetic.
    "PGO_TOOLS="
  ];

  buildFlags = [ "manyan" ];

  installTargets = [ "install" ];

  postInstall = ''
    install -Dm644 LICENSE "$out/share/licenses/manyan/LICENSE"
  '';

  meta = {
    description = "Fast C11 TLA+ model checker compatible with TLC and Apalache symbolic/typecheck modes";
    homepage = "https://github.com/soasme/manyan";
    license = lib.licenses.mit;
    mainProgram = "manyan";
    platforms = lib.platforms.unix;
  };
})
