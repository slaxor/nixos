# shellcheck shell=bash

run_garage() {
  local instance=${1:?usage: garage <slaxor|m11s> <command>}
  shift
  local tty=()
  if [[ -t 0 && -t 1 ]]; then
    tty=(-t)
  fi
  kubectl exec -i "${tty[@]}" -n "${instance}-garage" deploy/garage -- /garage "$@"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  run_garage "$@"
fi
