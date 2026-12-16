{ pkgs, formalPackages }:

pkgs.runCommand "sample-check" { } ''
  mkdir -p "$out"
  echo "${formalPackages.hello-free.pname}" > "$out/check"
''
