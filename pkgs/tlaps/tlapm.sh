#!@bash@/bin/bash
set -euo pipefail

export JAVA_HOME="${JAVA_HOME:-@jdk@}"
export PATH="${JAVA_HOME}/bin:@runtimePath@${PATH:+:${PATH}}"

args=()
if (($# > 0))
then
  args=("$@")
fi
argc="${#args[@]}"

use_sany=0
paths_to_check=()
i=0
after_double_dash=0
while ((i < argc))
do
  arg="${args[i]}"
  if ((after_double_dash == 0)) && [[ "${arg}" == "--" ]]
  then
    after_double_dash=1
    i=$((i + 1))
    continue
  fi
  if ((after_double_dash == 0))
  then
    case "${arg}" in
      --parser)
        if ((i + 1 < argc))
        then
          val="${args[i + 1]}"
          if [[ "${val}" == "SANY" || "${val}" == "sany" ]]
          then
            use_sany=1
          fi
          i=$((i + 2))
          continue
        fi
        ;;
      --parser=SANY|--parser=sany)
        use_sany=1
        i=$((i + 1))
        continue
        ;;
      -I|--cache-dir)
        if ((i + 1 < argc))
        then
          paths_to_check+=("${args[i + 1]}")
          i=$((i + 2))
          continue
        fi
        ;;
      -I=*|--cache-dir=*)
        paths_to_check+=("${arg#*=}")
        i=$((i + 1))
        continue
        ;;
      --toolbox)
        i=$((i + 3))
        continue
        ;;
      --stretch|--threads|--line)
        i=$((i + 2))
        continue
        ;;
      -C|--nofp|-*)
        i=$((i + 1))
        continue
        ;;
    esac
  fi
  paths_to_check+=("${arg}")
  i=$((i + 1))
done

if ((use_sany == 1))
then
  paths_to_check+=("${PWD}")
  unsafe_re='[[:space:];&|`$'\''"\\()<>]'
  for p in ${paths_to_check[@]+"${paths_to_check[@]}"}
  do
    if [[ "${p}" == -* ]] || [[ "${p}" =~ ${unsafe_re} ]]
    then
      printf 'tlapm: refusing --parser SANY with unsafe path or shell metacharacters: %s\n' "${p}" >&2
      printf 'tlapm: use default native TLAPM parser or a path without spaces, leading "-", or shell chars.\n' >&2
      exit 2
    fi
  done
fi

exec "@out@/libexec/tlaps/bin/tlapm" ${@+"$@"}
