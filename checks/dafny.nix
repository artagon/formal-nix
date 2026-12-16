{
  pkgs,
  hardening,
  formalPackages,
  formalDevShells,
}:

let
  lib = pkgs.lib;
  z3 = formalPackages.z3_4_16;
  dafny = formalPackages.dafny;
  z3Version = hardening.dafnyZ3Version;

  shellAssertions = [
    {
      name = "devshell-dafny-exists";
      ok =
        builtins.hasAttr "dafny" formalDevShells
        && lib.isDerivation formalDevShells.dafny
        && (formalDevShells.dafny.DOTNET_CLI_TELEMETRY_OPTOUT or null) == "1"
        && (formalDevShells.dafny.DOTNET_NOLOGO or null) == "1";
    }
    {
      name = "devshell-dafny-full-exists";
      ok =
        builtins.hasAttr "dafny-full" formalDevShells
        && lib.isDerivation formalDevShells.dafny-full
        && (formalDevShells.dafny-full.DOTNET_CLI_TELEMETRY_OPTOUT or null) == "1"
        && (formalDevShells.dafny-full.DOTNET_NOLOGO or null) == "1";
    }
  ];

  failedShellAssertions = builtins.filter (a: !a.ok) shellAssertions;
in
assert lib.assertMsg (failedShellAssertions == [ ]) (
  "dafny check failed devShell assertions: "
  + lib.concatMapStringsSep ", " (a: a.name) failedShellAssertions
);

pkgs.runCommand "formal-nix-dafny-check"
  {
    nativeBuildInputs = [
      pkgs.python3
    ];
  }
  ''
    set -euo pipefail

    work="$(mktemp -d)"
    trap 'rm -rf -- "$work"' EXIT

    export HOME="$work/home"
    export XDG_STATE_HOME="$work/state"
    export XDG_CACHE_HOME="$work/cache"
    mkdir -p "$HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

    # 1. Verify pinned Z3 4.16.0 binary and Dafny's relative symlink.
    z3_ver="$("${z3}/bin/z3" --version)"
    echo "z3_4_16 version: $z3_ver"
    case "$z3_ver" in
      *"${z3Version}"*) ;;
      *)
        echo "Expected z3_4_16 --version to report ${z3Version}, got: $z3_ver" >&2
        exit 1
        ;;
    esac

    pinned_z3_link="${dafny}/lib/dafny/z3/bin/z3-${z3Version}"
    if [[ ! -L "$pinned_z3_link" ]]; then
      echo "Expected symlink at $pinned_z3_link" >&2
      exit 1
    fi
    if [[ "$(readlink -f "$pinned_z3_link")" != "$(readlink -f "${z3}/bin/z3")" ]]; then
      echo "Pinned Z3 symlink target mismatch: $(readlink -f "$pinned_z3_link")" >&2
      exit 1
    fi

    # 2. Sample Dafny specification for verify + separate audit.
    cat > "$work/sample.dfy" <<'EOF'
    method Abs(x: int) returns (y: int)
      ensures y >= 0
      ensures y == x || y == -x
    {
      if x < 0 {
        y := -x;
      } else {
        y := x;
      }
    }
    EOF

    "${dafny}/bin/dafny" verify "$work/sample.dfy"
    audit_out="$("${dafny}/bin/dafny" audit "$work/sample.dfy")"
    printf '%s\n' "$audit_out"
    printf '%s\n' "$audit_out" | grep -Fq "0 findings"

    # 3. Conflicting-PATH test: hostile failing z3 earlier on PATH must NOT be used.
    mkdir -p "$work/fake-bin"
    cat > "$work/fake-bin/z3" <<'EOF'
    #!/bin/sh
    echo "HOSTILE_FAKE_Z3_INVOKED" >&2
    exit 99
    EOF
    chmod 0755 "$work/fake-bin/z3"

    resolved_z3="$(PATH="$work/fake-bin:$PATH" command -v z3)"
    if [[ "$resolved_z3" != "$work/fake-bin/z3" ]]; then
      echo "Expected fake z3 first on PATH, got: $resolved_z3" >&2
      exit 1
    fi

    conflict_stderr="$work/conflict.stderr"
    PATH="$work/fake-bin:$PATH" "${dafny}/bin/dafny" verify "$work/sample.dfy" 2>"$conflict_stderr"
    if grep -Fq "HOSTILE_FAKE_Z3_INVOKED" "$conflict_stderr"; then
      echo "Dafny unexpectedly invoked fake z3 from PATH" >&2
      cat "$conflict_stderr" >&2
      exit 1
    fi

    # 4. Missing-pin fail-closed exit 2 refusal test + -- boundary + --solver-path override.
    missing_z3="$work/does-not-exist/z3-${z3Version}"

    rc=0
    DAFNY_PINNED_Z3="$missing_z3" "${dafny}/bin/dafny" verify "$work/sample.dfy" \
      >"$work/missing.stdout" 2>"$work/missing.stderr" || rc=$?
    if [[ "$rc" -ne 2 ]]; then
      echo "Expected exit 2 for missing pinned Z3, got: $rc" >&2
      cat "$work/missing.stderr" >&2
      exit 1
    fi
    grep -Fq "pinned Z3 ${z3Version}" "$work/missing.stderr"

    # --solver-path after -- must NOT satisfy the option scan.
    rc=0
    DAFNY_PINNED_Z3="$missing_z3" "${dafny}/bin/dafny" run "$work/sample.dfy" -- --solver-path "${z3}/bin/z3" \
      >"$work/after-dd.stdout" 2>"$work/after-dd.stderr" || rc=$?
    if [[ "$rc" -ne 2 ]]; then
      echo "Expected exit 2 when --solver-path appears after --, got: $rc" >&2
      cat "$work/after-dd.stderr" >&2
      exit 1
    fi

    # Explicit --solver-path (both space and = forms) overrides the missing-pin check.
    DAFNY_PINNED_Z3="$missing_z3" "${dafny}/bin/dafny" verify --solver-path "${z3}/bin/z3" "$work/sample.dfy"
    DAFNY_PINNED_Z3="$missing_z3" "${dafny}/bin/dafny" verify "--solver-path=${z3}/bin/z3" "$work/sample.dfy"

    # 5. dafny server read-only store smoke test (default XDG_STATE_HOME + explicit --log-location).
    cat > "$work/lsp_smoke.py" <<'PY'
    import json
    import os
    import subprocess
    import sys

    def encode_lsp(payload: dict) -> bytes:
        body = json.dumps(payload).encode("utf-8")
        return f"Content-Length: {len(body)}\r\n\r\n".encode("ascii") + body

    def read_lsp_message(stream) -> dict:
        headers = {}
        while True:
            line = stream.readline()
            if not line:
                raise EOFError("EOF while reading LSP headers")
            if line in (b"\r\n", b"\n"):
                break
            k, _, v = line.decode("ascii", errors="replace").partition(":")
            headers[k.strip().lower()] = v.strip()
        length = int(headers["content-length"])
        body = stream.read(length)
        if len(body) != length:
            raise EOFError(f"Short LSP body: expected {length}, got {len(body)}")
        return json.loads(body.decode("utf-8"))

    cmd = sys.argv[1:]
    proc = subprocess.Popen(
        cmd,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    try:
        proc.stdin.write(encode_lsp({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {
                "processId": os.getpid(),
                "rootUri": None,
                "capabilities": {},
            },
        }))
        proc.stdin.flush()

        init_resp = None
        for _ in range(50):
            msg = read_lsp_message(proc.stdout)
            if msg.get("id") == 1:
                init_resp = msg
                break
        if init_resp is None or "result" not in init_resp or "capabilities" not in init_resp["result"]:
            raise RuntimeError(f"Unexpected LSP initialize response: {init_resp!r}")

        proc.stdin.write(encode_lsp({
            "jsonrpc": "2.0",
            "id": 2,
            "method": "shutdown",
            "params": None,
        }))
        proc.stdin.write(encode_lsp({
            "jsonrpc": "2.0",
            "method": "exit",
            "params": None,
        }))
        proc.stdin.flush()
        proc.stdin.close()

        rc = proc.wait(timeout=30)
        stderr_text = proc.stderr.read().decode("utf-8", errors="replace")
        if rc != 0:
            raise RuntimeError(f"dafny server exited with {rc}; stderr:\n{stderr_text}")
    except Exception:
        proc.kill()
        stderr_text = proc.stderr.read().decode("utf-8", errors="replace")
        sys.stderr.write(f"dafny server stderr:\n{stderr_text}\n")
        raise
    PY

    mkdir -p "$work/server-home" "$work/server-state"
    HOME="$work/server-home" XDG_STATE_HOME="$work/server-state" \
      python3 "$work/lsp_smoke.py" "${dafny}/bin/dafny" server
    if [[ ! -d "$work/server-state/dafny" ]]; then
      echo "Expected dafny server wrapper to create $work/server-state/dafny" >&2
      exit 1
    fi
    if [[ -z "$(ls -A "$work/server-state/dafny")" ]]; then
      echo "Expected dafny server to write log file(s) into $work/server-state/dafny" >&2
      exit 1
    fi

    # Unset XDG_STATE_HOME must fall back to $HOME/.local/state/dafny.
    mkdir -p "$work/server-home-only"
    env -u XDG_STATE_HOME HOME="$work/server-home-only" \
      python3 "$work/lsp_smoke.py" "${dafny}/bin/dafny" server
    if [[ ! -d "$work/server-home-only/.local/state/dafny" || -z "$(ls -A "$work/server-home-only/.local/state/dafny")" ]]; then
      echo "Expected dafny server fallback log file(s) in $work/server-home-only/.local/state/dafny" >&2
      exit 1
    fi

    # Explicit --log-location must be respected without creating XDG_STATE_HOME/dafny.
    mkdir -p "$work/server-state-unused" "$work/custom-server-logs"
    HOME="$work/server-home" XDG_STATE_HOME="$work/server-state-unused" \
      python3 "$work/lsp_smoke.py" "${dafny}/bin/dafny" server --log-location "$work/custom-server-logs"
    if [[ -e "$work/server-state-unused/dafny" ]]; then
      echo "Wrapper unexpectedly created XDG_STATE_HOME/dafny despite explicit --log-location" >&2
      exit 1
    fi
    if [[ -z "$(ls -A "$work/custom-server-logs")" ]]; then
      echo "Expected dafny server to write log file(s) into $work/custom-server-logs" >&2
      exit 1
    fi

    ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
      # 6. On Linux, unset XDG_RUNTIME_DIR must allocate a private 0700 temp dir and clean it up on exit.
      mkdir -p "$work/rt-tmp"
      env -u XDG_RUNTIME_DIR TMPDIR="$work/rt-tmp" "${dafny}/bin/dafny" verify "$work/sample.dfy"
      if [[ -n "$(ls -A "$work/rt-tmp")" ]]; then
        echo "Leftover temporary XDG_RUNTIME_DIR found after dafny exited:" >&2
        ls -la "$work/rt-tmp" >&2
        exit 1
      fi
    ''}

    mkdir -p "$out"
    cat > "$out/report.txt" <<EOF
    z3_version=$z3_ver
    pinned_z3_version=${z3Version}
    dafny_rev=${dafny.pinnedRev}
    checks_passed=all
    EOF
  ''
