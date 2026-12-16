{
  lib,
  stdenv,
  fetchFromGitHub,
}:

let
  shlibExt = stdenv.hostPlatform.extensions.sharedLibrary;
  shlibName = "libtree-sitter-lean${shlibExt}";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tree-sitter-lean";
  version = "0.2.0-20261201";

  src = fetchFromGitHub {
    owner = "Julian";
    repo = "tree-sitter-lean";
    rev = "eb87b4b1387e7962652075f5d1506119a8dfdea4";
    hash = "sha256-A0TfvO3C6X/9iqrONhIEFC2UFbDMKwlf4GQWNvHvdXs=";
  };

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
    languageName = "lean";
    astGrepLanguage = "lean";
    languageSymbol = "tree_sitter_lean";
    libraryPath = "lib/${shlibName}";
    extensions = [ "lean" ];
    expandoChar = "_";
  };

  meta = {
    description = "Tree-sitter ABI 15 grammar for the Lean 4 theorem prover";
    homepage = "https://github.com/Julian/tree-sitter-lean";
    license = lib.licenses.mit;
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
