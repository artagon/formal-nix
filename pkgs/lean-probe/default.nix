{
  lib,
  bash,
  runCommand,
  fetchFromGitHub,
  fetchPypi,
  python313Packages,
}:

let
  version = "0.4.0";

  # LeanProbe v0.4.0 requires mcp>=1.2.0,<2 (mcp.server.fastmcp.FastMCP).
  mcp_1 = python313Packages.buildPythonPackage {
    pname = "mcp";
    version = "1.30.0";
    format = "wheel";

    src = fetchPypi {
      pname = "mcp";
      version = "1.30.0";
      format = "wheel";
      dist = "py3";
      python = "py3";
      hash = "sha256-Zm7bUAlQPhBHydYDRqdW+UsmHwXMJiXyPUHHKP/EhNA=";
    };

    dependencies = with python313Packages; [
      anyio
      cryptography
      httpx
      httpx-sse
      jsonschema
      pydantic
      pydantic-settings
      pyjwt
      python-multipart
      sse-starlette
      starlette
      typing-extensions
      typing-inspection
      uvicorn
    ];

    doCheck = false;

    meta = {
      description = "Model Context Protocol SDK (1.x series for LeanProbe)";
      homepage = "https://github.com/modelcontextprotocol/python-sdk";
      license = lib.licenses.mit;
    };
  };

  # Patched LeanInteract: side-effect-free imports (no mkdir into read-only store
  # or $HOME on import) and Rich logs routed to stderr so MCP stdio JSON-RPC
  # streams cannot be corrupted.
  lean-interact = python313Packages.buildPythonPackage {
    pname = "lean-interact";
    version = "0.11.6";
    pyproject = true;

    src = fetchPypi {
      pname = "lean_interact";
      version = "0.11.6";
      hash = "sha256-suzCEHIUD0pMLI7PjV7vDXO+UPQgnZYguuuAuf1YctU=";
    };

    postPatch = ''
      substituteInPlace src/lean_interact/utils.py \
        --replace-fail \
          'from rich.logging import RichHandler' \
          $'from rich.console import Console\nfrom rich.logging import RichHandler' \
        --replace-fail \
          'handler = RichHandler(rich_tracebacks=True)' \
          'handler = RichHandler(console=Console(stderr=True), rich_tracebacks=True)' \
        --replace-fail \
          'DEFAULT_CACHE_DIR = ROOT_DIR / "cache"' \
          'DEFAULT_CACHE_DIR = Path(os.environ.get("LEAN_INTERACT_CACHE_DIR") or (Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache")) / "lean-interact"))' \
        --replace-fail \
          'os.makedirs(DEFAULT_CACHE_DIR, exist_ok=True)' \
          '# Side-effect-free import: cache directory is created only when explicitly enabled.'
    '';

    build-system = [ python313Packages.hatchling ];

    dependencies = with python313Packages; [
      filelock
      gitpython
      packaging
      psutil
      pydantic
      requests
      rich
      tqdm
    ];

    doCheck = false;

    meta = {
      description = "Python interface for interacting with the Lean 4 REPL (side-effect-free patched)";
      homepage = "https://github.com/augustepoiroux/LeanInteract";
      license = lib.licenses.mit;
    };
  };

  unwrapped = python313Packages.buildPythonApplication {
    pname = "lean-probe-unwrapped";
    inherit version;
    pyproject = true;

    src = fetchFromGitHub {
      owner = "epfl-lara";
      repo = "LeanProbe";
      tag = "v${version}";
      hash = "sha256-4mHl7SeOX/zlugaoi7xf7+2YOqDNavzpw8yUZNSvHRI=";
    };

    # Fail closed offline when no pre-staged local Lean REPL exists rather than
    # letting LeanInteract git-clone augustepoiroux/repl from GitHub.
    postPatch = ''
      python3 - <<'PY'
      from pathlib import Path

      path = Path("src/lean_probe/sessions.py")
      text = path.read_text(encoding="utf-8")

      old_import = "import time\n"
      new_import = "import os\nimport time\n"
      assert old_import in text, "expected import time in sessions.py"
      text = text.replace(old_import, new_import, 1)

      old_block = (
          '        kwargs: dict[str, Any] = {"lake_path": str(lake_path), "verbose": verbose}\n'
          '        if project_root is not None:\n'
          '            kwargs["project"] = LocalProject(directory=str(project_root), auto_build=auto_build)\n'
          '        if repl_dir is not None:\n'
          '            kwargs.update({"local_repl_path": str(repl_dir), "build_repl": False})\n'
          '        config = LeanREPLConfig(**kwargs)\n'
      )
      new_block = (
          '        kwargs: dict[str, Any] = {"lake_path": str(lake_path), "verbose": verbose}\n'
          '        if repl_dir is not None:\n'
          '            kwargs.update({"local_repl_path": str(repl_dir), "build_repl": False})\n'
          '        else:\n'
          '            allow_download = str(os.environ.get("LEAN_PROBE_ALLOW_REPL_DOWNLOAD", "")).strip().lower() in {\n'
          '                "1",\n'
          '                "true",\n'
          '                "yes",\n'
          '                "on",\n'
          '            }\n'
          '            if not allow_download:\n'
          '                return (\n'
          '                    None,\n'
          '                    None,\n'
          '                    "failed to start LeanInteract server: no pre-staged local Lean REPL found and "\n'
          '                    "automatic REPL download is disabled (pass --local-repl-path / "\n'
          '                    "LEAN_PROBE_LOCAL_REPL_PATH, pre-build .lake/packages/repl, or set "\n'
          '                    "LEAN_PROBE_ALLOW_REPL_DOWNLOAD=1 to opt in)",\n'
          '                )\n'
          '            cache_dir = os.environ.get("LEAN_INTERACT_CACHE_DIR") or str(\n'
          '                Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache")) / "lean-interact"\n'
          '            )\n'
          '            kwargs["cache_dir"] = cache_dir\n'
          '        if project_root is not None:\n'
          '            kwargs["project"] = LocalProject(directory=str(project_root), auto_build=auto_build)\n'
          '        config = LeanREPLConfig(**kwargs)\n'
      )
      assert old_block in text, "expected LeanREPLConfig block in sessions.py"
      text = text.replace(old_block, new_block, 1)
      path.write_text(text, encoding="utf-8")
      PY
    '';

    build-system = with python313Packages; [
      setuptools
      wheel
    ];

    dependencies = [
      lean-interact
      mcp_1
    ];

    doCheck = false;

    meta = {
      description = "Fast Lean 4 proof feedback CLI and warm-REPL stdio MCP server (unwrapped)";
      homepage = "https://github.com/epfl-lara/LeanProbe";
      license = lib.licenses.mit;
      mainProgram = "lean-probe";
    };
  };
in
runCommand "lean-probe-${version}"
  {
    pname = "lean-probe";
    inherit version;

    passthru = {
      inherit unwrapped lean-interact mcp_1;
    };

    meta = {
      description = "Hardened offline-first Lean 4 proof feedback CLI and warm-REPL stdio MCP server";
      homepage = "https://github.com/epfl-lara/LeanProbe";
      license = lib.licenses.mit;
      mainProgram = "lean-probe";
      platforms = lib.platforms.unix;
    };
  }
  ''
    mkdir -p "$out/bin" "$out/share/lean-probe/skills/lean-probe" "$out/share/licenses/lean-probe"
    install -Dm644 "${unwrapped.src}/LICENSE" "$out/share/licenses/lean-probe/LICENSE"
    install -Dm644 "${unwrapped.src}/src/lean_probe/skill/SKILL.md" "$out/share/lean-probe/skills/lean-probe/SKILL.md"

    cat > "$out/bin/lean-probe" <<'EOF'
    #!${bash}/bin/bash
    # Offline-first LeanProbe CLI and stdio MCP server wrapper (Bash 3.2+ compatible).
    set -euo pipefail

    export DO_NOT_TRACK="''${DO_NOT_TRACK:-1}"
    export ELAN_GITHUB_TOKEN_SOURCE="''${ELAN_GITHUB_TOKEN_SOURCE:-none}"
    export FASTMCP_HOST="''${FASTMCP_HOST:-127.0.0.1}"
    export LEAN_PROBE_AUTO_BUILD="''${LEAN_PROBE_AUTO_BUILD:-0}"
    export LEAN_PROBE_ALLOW_REPL_DOWNLOAD="''${LEAN_PROBE_ALLOW_REPL_DOWNLOAD:-0}"
    export PYTHONNOUSERSITE="''${PYTHONNOUSERSITE:-1}"
    export PYTHONUTF8="''${PYTHONUTF8:-1}"

    is_loopback_host() {
      case "$1" in
        127.0.0.1 | localhost | ::1 | "[::1]")
          return 0
          ;;
        *)
          return 1
          ;;
      esac
    }

    args=()
    if [[ $# -gt 0 ]]; then
      args=("$@")
    fi

    expect_val=""
    seen_subcmd=0
    for arg in ''${args[@]+"''${args[@]}"}; do
      if [[ "''${expect_val}" = "--host" ]]; then
        if ! is_loopback_host "''${arg}"; then
          printf "Error: lean-probe non-loopback --host ('%s') is disabled in this Nix build (loopback/stdio only).\n" "''${arg}" >&2
          exit 2
        fi
        expect_val=""
        continue
      elif [[ -n "''${expect_val}" ]]; then
        expect_val=""
        continue
      fi

      case "''${arg}" in
        --)
          break
          ;;
        --host)
          expect_val="--host"
          ;;
        --host=*)
          host_val="''${arg#--host=}"
          if ! is_loopback_host "''${host_val}"; then
            printf "Error: lean-probe non-loopback --host ('%s') is disabled in this Nix build (loopback/stdio only).\n" "''${host_val}" >&2
            exit 2
          fi
          ;;
        --cwd | --timeout-s | --local-repl-path | --lake-path | --code | --code-file)
          expect_val="''${arg}"
          ;;
        --replacement | --replacement-file | --theorem-id | --cases-file | --runs)
          expect_val="''${arg}"
          ;;
        --warmups | --external-command | --results-dir | --label | --case)
          expect_val="''${arg}"
          ;;
        --max-declarations | --max-cutoffs | --client | --skills-dir | --home)
          expect_val="''${arg}"
          ;;
        -*)
          ;;
        *)
          if [[ "''${seen_subcmd}" -eq 0 ]]; then
            seen_subcmd=1
            case "''${arg}" in
              update | self-update | upgrade)
                printf '%s\n' "Error: Nix manages lean-probe upgrades; in-place self-updates are disabled." >&2
                exit 2
                ;;
            esac
          fi
          ;;
      esac
    done

    if [[ "''${expect_val}" = "--host" ]]; then
      printf '%s\n' "Error: --host requires a loopback address (127.0.0.1, localhost, or ::1)." >&2
      exit 2
    fi

    exec "${unwrapped}/bin/lean-probe" ''${args[@]+"''${args[@]}"}
    EOF
    chmod 0755 "$out/bin/lean-probe"
  ''
