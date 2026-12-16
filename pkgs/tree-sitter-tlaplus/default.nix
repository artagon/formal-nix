{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchpatch2,
}:

let
  shlibExt = stdenv.hostPlatform.extensions.sharedLibrary;
  shlibName = "libtree-sitter-tlaplus${shlibExt}";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tree-sitter-tlaplus";
  version = "1.5.0";

  src = fetchFromGitHub {
    owner = "tlaplus-community";
    repo = "tree-sitter-tlaplus";
    tag = finalAttrs.version;
    hash = "sha256-k34gkAd0ueXEAww/Hc1mtBfn0Kp1pIBQtjDZ9GQeB4Q=";
  };

  # Upstream post-1.5.0 fixes: tree-sitter.json metadata and two scanner.c UB fixes.
  patches = [
    (fetchpatch2 {
      name = "update-tree-sitter-json-name.patch";
      url = "https://github.com/tlaplus-community/tree-sitter-tlaplus/commit/2d831940c782850f64dabf5b7b17e9e51f7f0ebb.patch?full_index=1";
      hash = "sha256-Zr5a+/mFrJartQ9ntkO7mJfC25JLIevXUyPfq2j3NKo=";
    })
    (fetchpatch2 {
      name = "fix-scanner-nested-scan-ub.patch";
      url = "https://github.com/tlaplus-community/tree-sitter-tlaplus/commit/8d749f9a598b47b7110c7340006c8eb8a9552566.patch?full_index=1";
      hash = "sha256-f2GRFcu6XASSmFZuWhMNhW6fq+x/M1BnC5M4WDhqTZw=";
    })
    (fetchpatch2 {
      name = "fix-scanner-const-array-delete-ub.patch";
      url = "https://github.com/tlaplus-community/tree-sitter-tlaplus/commit/add40814fda369f6efd989977b2c498aaddde984.patch?full_index=1";
      hash = "sha256-Cx9RQ9QUYpLHQIVsIKT1cPm5id3Hx6X0DH029QJnKwc=";
    })
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    mkdir -p build
    "$CC" -std=c11 -O2 -fPIC -Isrc \
      ${
        if stdenv.hostPlatform.isDarwin then
          ''-dynamiclib -Wl,-install_name,"$out/lib/${shlibName}"''
        else
          ''-shared -Wl,-soname,"${shlibName}"''
      } \
      src/parser.c src/scanner.c \
      -o "build/${shlibName}"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 "build/${shlibName}" "$out/lib/${shlibName}"
    ln -s "lib/${shlibName}" "$out/parser"

    mkdir -p "$out/share/${finalAttrs.pname}"
    for f in LICENSE README.md grammar.js tree-sitter.json; do
      if [ -f "$f" ]; then
        install -Dm644 "$f" "$out/share/${finalAttrs.pname}/$f"
      fi
    done
    if [ -d queries ]; then
      cp -r queries "$out/share/${finalAttrs.pname}/queries"
      ln -s "share/${finalAttrs.pname}/queries" "$out/queries"
    fi
    if [ -f "$out/share/${finalAttrs.pname}/tree-sitter.json" ]; then
      ln -s "share/${finalAttrs.pname}/tree-sitter.json" "$out/tree-sitter.json"
    fi
    runHook postInstall
  '';

  passthru = {
    languageName = "tlaplus";
    astGrepLanguage = "tlaplus";
    languageSymbol = "tree_sitter_tlaplus";
    libraryPath = "lib/${shlibName}";
    extensions = [ "tla" ];
    expandoChar = "_";
  };

  meta = {
    description = "Tree-sitter grammar for TLA+ and PlusCal with scanner UB fixes";
    homepage = "https://github.com/tlaplus-community/tree-sitter-tlaplus";
    license = lib.licenses.mit;
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
