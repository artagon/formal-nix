{
  lib,
  runCommand,
  hardening,
}:

runCommand "restricted-demo"
  {
    pname = "restricted-demo";
    version = "0.0.1";
    meta = {
      description = "Synthetic restricted package fixture (non-free rider)";
      license = hardening.restrictedLicenses.apache20NoMl;
      platforms = lib.platforms.all;
    };
  }
  ''
    mkdir -p "$out"
    echo "restricted" > "$out/status"
  ''
