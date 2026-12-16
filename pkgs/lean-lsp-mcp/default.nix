{
  lib,
  bash,
  ripgrep,
  runCommand,
  fetchFromGitHub,
  fetchPypi,
  python313Packages,
  hardening,
}:

let
  version = "0.33.0";

  leanclient = python313Packages.buildPythonPackage {
    pname = "leanclient";
    version = "0.13.2";
    pyproject = true;

    src = fetchPypi {
      pname = "leanclient";
      version = "0.13.2";
      hash = "sha256-MaypVPEGgFvIzClr7vOmzIAYB+FtSFMiv6gIgds2iS8=";
    };

    build-system = [ python313Packages.hatchling ];

    dependencies = with python313Packages; [
      orjson
      psutil
      tqdm
      watchfiles
    ];

    doCheck = false;

    meta = {
      description = "Python client for interacting with the Lean 4 language server";
      homepage = "https://github.com/oOo0oOo/leanclient";
      license = lib.licenses.mit;
    };
  };

  unwrapped = python313Packages.buildPythonApplication {
    pname = "lean-lsp-mcp-unwrapped";
    inherit version;
    pyproject = true;

    src = fetchFromGitHub {
      owner = "oOo0oOo";
      repo = "lean-lsp-mcp";
      tag = "v${version}";
      hash = "sha256-hpur2AdjvYv5mQ3tAHF4ZcK9HNKFCQwIaqYeYwkx4Yk=";
    };

    build-system = [ python313Packages.setuptools ];

    nativeBuildInputs = [ python313Packages.pythonRelaxDepsHook ];

    # nixpkgs tracks mcp 2.3.0; lean-lsp-mcp v0.33.0 pins mcp[cli]==2.2.0.
    pythonRelaxDeps = [ "mcp" ];

    dependencies = with python313Packages; [
      certifi
      leanclient
      mcp
      orjson
      psutil
      python-dotenv
      rich
      typer
    ];

    doCheck = false;

    meta = {
      description = "MCP server for Lean 4 theorem proving via Language Server Protocol (unwrapped)";
      homepage = "https://github.com/oOo0oOo/lean-lsp-mcp";
      license = lib.licenses.mit;
      mainProgram = "lean-lsp-mcp";
    };
  };

  defaultRemoteToolsCsv = lib.concatStringsSep "," hardening.leanLspRemoteTools;
in
runCommand "lean-lsp-mcp-${version}"
  {
    pname = "lean-lsp-mcp";
    inherit version;

    passthru = {
      inherit unwrapped leanclient;
    };

    meta = {
      description = "Hardened local-first MCP server for Lean 4 theorem proving via Language Server Protocol";
      homepage = "https://github.com/oOo0oOo/lean-lsp-mcp";
      license = lib.licenses.mit;
      mainProgram = "lean-lsp-mcp";
      platforms = lib.platforms.unix;
    };
  }
  ''
    mkdir -p "$out/bin" "$out/share/licenses/lean-lsp-mcp"
    install -Dm644 "${unwrapped.src}/LICENSE" "$out/share/licenses/lean-lsp-mcp/LICENSE"

    cat > "$out/bin/lean-lsp-mcp" <<'EOF'
    #!${bash}/bin/bash
    # Local-first Lean LSP MCP server wrapper (Bash 3.2+ compatible).
    set -euo pipefail

    export PATH="''${PATH:-/usr/bin:/bin}:${ripgrep}/bin"
    export DO_NOT_TRACK="''${DO_NOT_TRACK:-1}"
    export PYTHONNOUSERSITE="''${PYTHONNOUSERSITE:-1}"
    export PYTHONUTF8="''${PYTHONUTF8:-1}"

    trim_ws() {
      local s="$1"
      s="''${s#"''${s%%[![:space:]]*}"}"
      s="''${s%"''${s##*[![:space:]]}"}"
      printf '%s' "''${s}"
    }

    parse_opt_in() {
      local primary_name="$1"
      local primary_val="$2"
      local fallback_name="$3"
      local fallback_val="$4"
      local raw=""
      local var_name=""

      primary_val="$(trim_ws "''${primary_val}")"
      fallback_val="$(trim_ws "''${fallback_val}")"
      if [[ -n "''${primary_val}" ]]; then
        raw="''${primary_val}"
        var_name="''${primary_name}"
      elif [[ -n "''${fallback_val}" ]]; then
        raw="''${fallback_val}"
        var_name="''${fallback_name}"
      else
        return 1
      fi

      case "''${raw}" in
        1 | [Tt][Rr][Uu][Ee] | [Yy][Ee][Ss] | [Oo][Nn])
          return 0
          ;;
        0 | [Ff][Aa][Ll][Ss][Ee] | [Nn][Oo] | [Oo][Ff][Ff])
          return 1
          ;;
        *)
          printf "Warning: ignoring invalid boolean %s='%s' (failing closed).\n" "''${var_name}" "''${raw}" >&2
          return 1
          ;;
      esac
    }

    union_disabled_tools() {
      local rest="''${1//[[:space:]]/,},"
      local result="${defaultRemoteToolsCsv}"
      local tok=""

      while [[ -n "''${rest}" ]]; do
        tok="''${rest%%,*}"
        rest="''${rest#*,}"
        [[ -z "''${tok}" ]] && continue
        if [[ ",''${result}," != *",''${tok},"* ]]; then
          result="''${result},''${tok}"
        fi
      done

      printf '%s' "''${result}"
    }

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

    is_host_flag() {
      local f="$1"
      [[ "''${#f}" -ge 4 && "--host" == "''${f}"* ]]
    }

    is_disable_tools_flag() {
      local f="$1"
      [[ "''${#f}" -ge 3 && "--disable-tools" == "''${f}"* ]]
    }

    reject_non_loopback() {
      printf "Error: non-loopback --host '%s' is disabled by default. " "$1" >&2
      printf "Set HOMEBREW_LEAN_LSP_MCP_ALLOW_NON_LOOPBACK=1 or LEAN_LSP_MCP_ALLOW_NON_LOOPBACK=1 to override.\n" >&2
      exit 2
    }

    remote_search_enabled=0
    if parse_opt_in \
      "HOMEBREW_LEAN_LSP_MCP_REMOTE_SEARCH" "''${HOMEBREW_LEAN_LSP_MCP_REMOTE_SEARCH:-}" \
      "LEAN_LSP_MCP_REMOTE_SEARCH" "''${LEAN_LSP_MCP_REMOTE_SEARCH:-}"; then
      remote_search_enabled=1
    fi

    allow_non_loopback=0
    if parse_opt_in \
      "HOMEBREW_LEAN_LSP_MCP_ALLOW_NON_LOOPBACK" "''${HOMEBREW_LEAN_LSP_MCP_ALLOW_NON_LOOPBACK:-}" \
      "LEAN_LSP_MCP_ALLOW_NON_LOOPBACK" "''${LEAN_LSP_MCP_ALLOW_NON_LOOPBACK:-}"; then
      allow_non_loopback=1
    fi

    if [[ "''${remote_search_enabled}" -eq 0 ]]; then
      disabled_tools="$(union_disabled_tools "''${LEAN_MCP_DISABLED_TOOLS:-}")"
      export LEAN_MCP_DISABLED_TOOLS="''${disabled_tools}"
      export LEAN_LOOGLE_LOCAL_ONLY="true"
    fi

    args=()
    expect_val=""
    stop_scan=0

    for arg in "$@"; do
      if [[ "''${stop_scan}" -eq 1 ]]; then
        args+=("''${arg}")
        continue
      fi

      if [[ "''${expect_val}" == "host" ]]; then
        if [[ "''${allow_non_loopback}" -eq 0 ]] && ! is_loopback_host "''${arg}"; then
          reject_non_loopback "''${arg}"
        fi
        args+=("''${arg}")
        expect_val=""
        continue
      elif [[ "''${expect_val}" == "disable-tools" ]]; then
        if [[ "''${remote_search_enabled}" -eq 0 && -n "''${arg}" ]]; then
          merged_tools="$(union_disabled_tools "''${arg}")"
          args+=("''${merged_tools}")
        else
          args+=("''${arg}")
        fi
        expect_val=""
        continue
      elif [[ "''${expect_val}" == "other" ]]; then
        args+=("''${arg}")
        expect_val=""
        continue
      fi

      case "''${arg}" in
        --)
          stop_scan=1
          args+=("''${arg}")
          ;;
        --*=*)
          flag="''${arg%%=*}"
          val="''${arg#*=}"
          if is_host_flag "''${flag}"; then
            if [[ "''${allow_non_loopback}" -eq 0 ]] && ! is_loopback_host "''${val}"; then
              reject_non_loopback "''${val}"
            fi
            args+=("''${arg}")
          elif is_disable_tools_flag "''${flag}"; then
            if [[ "''${remote_search_enabled}" -eq 0 && -n "''${val}" ]]; then
              merged_tools="$(union_disabled_tools "''${val}")"
              args+=("''${flag}=''${merged_tools}")
            else
              args+=("''${arg}")
            fi
          else
            args+=("''${arg}")
          fi
          ;;
        --transport | --port | --lean-project-path | --tool-descriptions | --instructions | --loogle-cache-dir | --repl-timeout)
          expect_val="other"
          args+=("''${arg}")
          ;;
        --*)
          if is_host_flag "''${arg}"; then
            expect_val="host"
          elif is_disable_tools_flag "''${arg}"; then
            expect_val="disable-tools"
          fi
          args+=("''${arg}")
          ;;
        *)
          args+=("''${arg}")
          ;;
      esac
    done

    exec "${unwrapped}/bin/lean-lsp-mcp" ''${args[@]+"''${args[@]}"}
    EOF
    chmod 0755 "$out/bin/lean-lsp-mcp"
  ''
