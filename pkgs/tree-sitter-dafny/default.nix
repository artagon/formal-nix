{
  lib,
  stdenv,
  fetchFromGitHub,
}:

let
  shlibExt = stdenv.hostPlatform.extensions.sharedLibrary;
  shlibName = "libtree-sitter-dafny${shlibExt}";
in
stdenv.mkDerivation (finalAttrs: {
  pname = "tree-sitter-dafny";
  version = "0.1.0-20260630";

  src = fetchFromGitHub {
    owner = "hath995";
    repo = "tree-sitter-dafny";
    rev = "8085572ab23ba703a1f5c1cf753136a3508c68a6";
    hash = "sha256-WQ5smsdX4O7c3NgmVLaBiW0S44JUiLu5uRXOsDpLr7k=";
  };

  dontConfigure = true;

  # src/parser.c is ~55.6 MB (ABI 14); compile at -O1 so compilation stays
  # fast and memory-bounded across macOS and Linux runners.
  buildPhase = ''
    runHook preBuild
    mkdir -p build
    "$CC" -std=c11 -O1 -fPIC -Isrc \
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
    languageName = "dafny";
    astGrepLanguage = "dafny";
    languageSymbol = "tree_sitter_dafny";
    libraryPath = "lib/${shlibName}";
    extensions = [ "dfy" ];
    expandoChar = "_";
  };

  meta = {
    description = "Tree-sitter grammar for the Dafny verification-aware language";
    homepage = "https://github.com/hath995/tree-sitter-dafny";
    license = lib.licenses.mit;
    platforms = [
      "aarch64-darwin"
      "aarch64-linux"
      "x86_64-linux"
    ];
  };
})
