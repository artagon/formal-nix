{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  hardening,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "code-proof";
  version = "0-unstable-2026-12-15";

  src = fetchFromGitHub {
    owner = "facebookresearch";
    repo = "code-proof";
    rev = "cfc4616452dbd273e2a14286441f40b89d174c9f";
    hash = "sha256-leTu9n6Sk8i2MBobhKFTVeaigOAusuHEl+jjaw8e68U=";
  };

  dontConfigure = true;
  dontBuild = true;
  dontPatchShebangs = true;

  # Passive asset staging only: never auto-execute upstream install.sh or mutating preflight.sh.
  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/code-proof" "$out/share/licenses/code-proof"
    cp -r . "$out/share/code-proof/"

    install -Dm644 LICENSE "$out/share/licenses/code-proof/LICENSE"
    if [ -f NOTICE ]; then
      install -Dm644 NOTICE "$out/share/licenses/code-proof/NOTICE"
    fi

    runHook postInstall
  '';

  meta = {
    description = "Passively staged upstream code-proof verification assets (restricted non-ML-training rider)";
    homepage = "https://github.com/facebookresearch/code-proof";
    license = hardening.restrictedLicenses.apache20NoMl;
    platforms = lib.platforms.unix;
  };
})
