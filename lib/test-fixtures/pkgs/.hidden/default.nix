{ lib, runCommand }:

runCommand "hidden-should-be-ignored"
  {
    meta = {
      description = "Hidden package fixture that auto-discovery must ignore";
      license = lib.licenses.mit;
    };
  }
  ''
    mkdir -p "$out"
  ''
