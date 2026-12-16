#!@bash@/bin/bash
set -euo pipefail

export DOTNET_CLI_TELEMETRY_OPTOUT="@dotnetTelemetryOptOut@"
export DOTNET_NOLOGO="@dotnetNoLogo@"
export DOTNET_ROOT="@dotnetRuntime@/share/dotnet"
export PATH="${PATH:+${PATH}:}@dotnetRuntime@/bin"
@linuxLdLibraryPath@

pinned_z3="${DAFNY_PINNED_Z3:-@out@/lib/dafny/z3/bin/z3-@z3Version@}"
dafny_bin="@out@/lib/dafny/Dafny"

args=()
if (( $# > 0 )); then
  args=("$@")
fi
argc=${#args[@]}

has_solver_path=0
has_log_location=0
has_help=0
subcommand=""
subcommand_idx=-1

i=0
while (( i < argc )); do
  arg="${args[i]}"
  if [[ "${arg}" == "--" ]]; then
    break
  fi

  case "${arg}" in
    --solver-path)
      if (( i + 1 < argc )) && [[ -n "${args[i + 1]}" ]]; then
        has_solver_path=1
        i=$(( i + 2 ))
        continue
      fi
      ;;
    --solver-path=?*|--solver-path:?*)
      has_solver_path=1
      i=$(( i + 1 ))
      continue
      ;;
    --log-location)
      if (( i + 1 < argc )) && [[ -n "${args[i + 1]}" ]]; then
        has_log_location=1
        i=$(( i + 2 ))
        continue
      fi
      ;;
    --log-location=?*|--log-location:?*)
      has_log_location=1
      i=$(( i + 1 ))
      continue
      ;;
    -h|--help|-\?)
      has_help=1
      i=$(( i + 1 ))
      continue
      ;;
  esac

  if [[ -z "${subcommand}" && "${arg}" != -* ]]; then
    subcommand="${arg}"
    subcommand_idx="${i}"
  fi

  i=$(( i + 1 ))
done

if (( has_solver_path == 0 )); then
  if [[ ! -f "${pinned_z3}" || ! -x "${pinned_z3}" ]]; then
    printf 'dafny: pinned Z3 %s binary is missing or not executable at %s (pass --solver-path to override)\n' \
      '@z3Version@' "${pinned_z3}" >&2
    exit 2
  fi
fi

final_args=()
if [[ "${subcommand}" == "server" && ${has_log_location} -eq 0 && ${has_help} -eq 0 ]]; then
  if [[ -n "${XDG_STATE_HOME:-}" ]]; then
    log_dir="${XDG_STATE_HOME}/dafny"
  elif [[ -n "${HOME:-}" ]]; then
    log_dir="${HOME}/.local/state/dafny"
  else
    printf 'dafny: cannot determine writable log directory for server (set XDG_STATE_HOME, HOME, or --log-location)\n' >&2
    exit 2
  fi
  "@coreutils@/bin/mkdir" -p "${log_dir}"

  j=0
  while (( j <= subcommand_idx )); do
    final_args+=("${args[j]}")
    j=$(( j + 1 ))
  done
  final_args+=("--log-location" "${log_dir}")
  while (( j < argc )); do
    final_args+=("${args[j]}")
    j=$(( j + 1 ))
  done
elif (( argc > 0 )); then
  final_args=("${args[@]}")
fi

tmp_runtime_dir=""
cleanup_runtime_dir() {
  if [[ -n "${tmp_runtime_dir}" ]]; then
    "@coreutils@/bin/rm" -rf -- "${tmp_runtime_dir}"
  fi
}

if [[ "$("@coreutils@/bin/uname" -s)" == "Linux" ]]; then
  if [[ -z "${XDG_RUNTIME_DIR:-}" || ! -d "${XDG_RUNTIME_DIR}" ]]; then
    tmp_runtime_dir="$("@coreutils@/bin/mktemp" -d "${TMPDIR:-/tmp}/dafny-runtime.XXXXXXXXXX")"
    "@coreutils@/bin/chmod" 0700 "${tmp_runtime_dir}"
    export XDG_RUNTIME_DIR="${tmp_runtime_dir}"
    trap cleanup_runtime_dir EXIT
  fi
fi

if [[ -n "${tmp_runtime_dir}" ]]; then
  rc=0
  if (( ${#final_args[@]} > 0 )); then
    "${dafny_bin}" "${final_args[@]}" || rc=$?
  else
    "${dafny_bin}" || rc=$?
  fi
  exit "${rc}"
fi

if (( ${#final_args[@]} > 0 )); then
  exec "${dafny_bin}" "${final_args[@]}"
else
  exec "${dafny_bin}"
fi
