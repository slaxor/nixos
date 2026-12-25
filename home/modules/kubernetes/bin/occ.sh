# shellcheck shell=bash

run_occ() {
  local instance=${1:?usage: occ <slaxor|m11s> <command>}
  shift
  local tty=()
  if [[ -t 0 && -t 1 ]]; then
    tty=(-t)
  fi
  kubectl exec -i "${tty[@]}" -n "${instance}-cloud" deploy/nextcloud -c nextcloud -- \
    runuser -u www-data -- php occ "$@"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  run_occ "$@"
fi
