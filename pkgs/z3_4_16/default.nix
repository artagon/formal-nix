{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  python3,
  fixDarwinDylibNames,
  versionCheckHook,
  hardening,
}:

let
  pinnedVersion = hardening.dafnyZ3Version;
in
assert lib.assertMsg (
  pinnedVersion == "4.16.0"
) "pkgs/z3_4_16 is frozen at 4.16.0; update src hash in lockstep with hardening.dafnyZ3Version";

stdenv.mkDerivation (finalAttrs: {
  pname = "z3";
  version = pinnedVersion;

  src = fetchFromGitHub {
    owner = "Z3Prover";
    repo = "z3";
    tag = "z3-${finalAttrs.version}";
    hash = "sha256-DnhX3kxggnFmyYwXEPBsBA1rh4oor1oIJR5TMJk/jvc=";
  };

  strictDeps = true;

  nativeBuildInputs = [
    cmake
    ninja
    python3
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [ fixDarwinDylibNames ];

  enableParallelBuilding = true;

  postPatch = ''
    substituteInPlace z3.pc.cmake.in \
      --replace-fail "\''${exec_prefix}/@CMAKE_INSTALL_LIBDIR@" "@CMAKE_INSTALL_FULL_LIBDIR@" \
      --replace-fail "\''${prefix}/@CMAKE_INSTALL_INCLUDEDIR@" "@CMAKE_INSTALL_FULL_INCLUDEDIR@"
  '';

  cmakeFlags = [
    (lib.cmakeBool "Z3_BUILD_PYTHON_BINDINGS" false)
    (lib.cmakeBool "Z3_INSTALL_PYTHON_BINDINGS" false)
    (lib.cmakeBool "Z3_BUILD_JAVA_BINDINGS" false)
    (lib.cmakeBool "Z3_INSTALL_JAVA_BINDINGS" false)
    (lib.cmakeBool "Z3_BUILD_OCAML_BINDINGS" false)
    (lib.cmakeBool "Z3_SINGLE_THREADED" false)
    (lib.cmakeBool "Z3_BUILD_LIBZ3_SHARED" (!stdenv.hostPlatform.isStatic))
    (lib.cmakeFeature "CMAKE_INSTALL_PREFIX" (placeholder "out"))
    (lib.cmakeBool "Z3_BUILD_TEST_EXECUTABLES" false)
    (lib.cmakeBool "Z3_ENABLE_EXAMPLE_TARGETS" false)
  ];

  postInstall = ''
    install -Dm644 ../LICENSE.txt "$out/share/licenses/z3/LICENSE.txt"
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = "--version";

  meta = {
    description = "Z3 theorem prover and SMT solver frozen at ${finalAttrs.version} for Dafny";
    mainProgram = "z3";
    homepage = "https://github.com/Z3Prover/z3";
    changelog = "https://github.com/Z3Prover/z3/releases/tag/z3-${finalAttrs.version}";
    license = lib.licenses.mit;
    platforms = lib.platforms.unix;
  };
})
