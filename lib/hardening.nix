{ lib }:

let
  isFreeLicense =
    license:
    if builtins.isList license then
      lib.all isFreeLicense license
    else if builtins.isAttrs license then
      (license.free or true)
    else if builtins.isString license then
      !(lib.hasPrefix "unfree" license)
    else
      true;

  isFreePackage =
    drv:
    let
      meta = drv.meta or { };
    in
    !(meta.unfree or false) && isFreeLicense (meta.license or [ ]);
in
{
  # Prevent elan (v4.4+) from invoking `gh auth token` for non-default origins.
  ELAN_GITHUB_TOKEN_SOURCE = "none";

  elanEnv = {
    ELAN_GITHUB_TOKEN_SOURCE = "none";
  };

  dotnetEnv = {
    DOTNET_CLI_TELEMETRY_OPTOUT = "1";
    DOTNET_NOLOGO = "1";
  };

  # Environment variable gating upstream TLA+ execution statistics when patched.
  tlaplusTelemetryOptInVar = "TLAPLUS_ENABLE_STATS";

  tlaplusEnv = {
    TLAPLUS_ENABLE_STATS = "0";
  };

  # Pinned Z3 version required by Dafny's DefaultZ3Version.
  dafnyZ3Version = "4.16.0";

  # Remote search tools disabled by default in hardened lean-lsp-mcp wrappers.
  leanLspRemoteTools = [
    "lean_leansearch"
    "lean_leanfinder"
    "lean_hammer_premise"
    "lean_loogle"
  ];

  leanLspEnv = {
    LEAN_LOOGLE_LOCAL_ONLY = "true";
  };

  # Explicit allowlist of restricted formal packages isolated under
  # `legacyPackages.<system>.restricted` (opt-in only; never in `packages`).
  restrictedPackageNames = [
    "lhl"
    "proofcert"
    "code-proof"
    "code-proof-shell"
  ];

  # Custom non-SPDX license descriptors for restricted derivations.
  restrictedLicenses = {
    apache20NoMl = {
      fullName = "Apache-2.0 with Non-ML Training/Evaluation Restriction Rider";
      shortName = "apache-2.0-no-ml";
      free = false;
      redistributable = false;
    };
  };

  inherit isFreeLicense isFreePackage;
}
