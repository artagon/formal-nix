{
  lib,
  fetchFromGitHub,
  leanPackages,
  hardening,
}:

leanPackages.buildLakePackage (finalAttrs: {
  pname = "lhl";
  version = "0-unstable-2026-12-15";

  src = fetchFromGitHub {
    owner = "facebookresearch";
    repo = "leanified-hoare-logic";
    rev = "1cd8c69c00f9295cbe2bd82861cafbd2684ea480";
    hash = "sha256-VnzoEoPOpkSVeOFERuhBhQvqwnffTAIQ9f0FmR9e3FI=";
  };

  leanPackageName = "LHL";

  buildTargets = [
    "LHL"
    "LHLConc"
    "lhl-elab"
    "lhl-check"
  ];

  postInstall = ''
    mkdir -p "$out/share/licenses/lhl"
    install -Dm644 LICENSE "$out/share/licenses/lhl/LICENSE"
    if [ -f NOTICE ]; then
      install -Dm644 NOTICE "$out/share/licenses/lhl/NOTICE"
    fi
    if [ -d LICENSES ]; then
      cp -r LICENSES "$out/share/licenses/lhl/LICENSES"
    fi
  '';

  meta = {
    description = "Leanified Hoare Logic (LHL) imperative verification framework and concurrency library (restricted non-ML-training rider)";
    homepage = "https://github.com/facebookresearch/leanified-hoare-logic";
    license = hardening.restrictedLicenses.apache20NoMl;
    platforms = lib.platforms.unix;
  };
})
