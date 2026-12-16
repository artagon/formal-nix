#!@bash@/bin/bash
set -euo pipefail

export JAVA_HOME="${JAVA_HOME:-@jdk@}"
export PATH="@coreutils@/bin${PATH:+:${PATH}}"
@linuxLdLibraryPath@

java_bin="${JAVA_HOME}/bin/java"
apalache_jar="${APALACHE_JAR:-@out@/lib/apalache.jar}"

args=()
if (($# > 0))
then
  args=("$@")
fi
argc="${#args[@]}"

subcommand=""
has_help=0
i=0
while ((i < argc))
do
  arg="${args[i]}"
  if [[ "${arg}" == "--" ]]
  then
    break
  fi
  case "${arg}" in
    -h|--help)
      has_help=1
      i=$((i + 1))
      continue
      ;;
    --config-file|--out-dir|--run-dir|--features|--smt-encoding|--smt-solver|--tuning-options-file|--tuning-options|--write-intermediate)
      i=$((i + 2))
      continue
      ;;
    --*)
      i=$((i + 1))
      continue
      ;;
    -*)
      i=$((i + 1))
      continue
      ;;
  esac
  if [[ -z "${subcommand}" ]]
  then
    subcommand="${arg}"
  fi
  i=$((i + 1))
done

if [[ "${subcommand}" == "server" && ${has_help} -eq 0 ]]
then
  allow="${APALACHE_ALLOW_WILDCARD_BIND:-0}"
  if [[ "${allow}" != "1" && "${allow}" != "true" ]]
  then
    printf 'apalache-mc: refusing to start gRPC server because upstream binds 0.0.0.0 (all interfaces).\n' >&2
    printf 'apalache-mc: set APALACHE_ALLOW_WILDCARD_BIND=1 only on a trusted network.\n' >&2
    exit 2
  fi
fi

jvm_args="${JVM_ARGS:-}"
jvm_gc_args="${JVM_GC_ARGS:-}"
jvm_compat_args=""
if "${java_bin}" --sun-misc-unsafe-memory-access=allow -version >/dev/null 2>&1
then
  jvm_compat_args="--sun-misc-unsafe-memory-access=allow"
fi

if [[ ! "${jvm_args}" =~ -Xmx && ! "${jvm_args}" =~ -XX:MaxRAMPercentage ]]
then
  jvm_args="${jvm_args:+${jvm_args} }-Xmx4096m"
fi

if [[ -z "${jvm_gc_args}" ]]
then
  jvm_gc_args="-XX:+UseG1GC -XX:G1PeriodicGCInterval=600000 -XX:+G1PeriodicGCInvokesConcurrent"
fi

tmp_base="${TMPDIR:-/tmp}"
mkdir -p "${tmp_base}"
java_io_tmpdir="$(mktemp -d "${tmp_base%/}/SANY.XXXXXXXXXX")"

user_home_args=()
if [[ -n "${HOME:-}" ]]
then
  user_home_args=("-Duser.home=${HOME}")
fi

# shellcheck disable=SC2086
exec "${java_bin}" ${jvm_compat_args} ${jvm_args} ${jvm_gc_args} \
  ${user_home_args[@]+"${user_home_args[@]}"} \
  "-Djava.io.tmpdir=${java_io_tmpdir}" \
  -jar "${apalache_jar}" ${@+"$@"}
