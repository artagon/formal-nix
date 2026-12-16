{ pkgs, devShells }:

pkgs.mkShell {
  name = "sample-ext-shell";
  inputsFrom = [ devShells.sample ];
}
