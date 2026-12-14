# shellcheck shell=bash

p() {
  local file="${1}"
  shift
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git patch "${@}" "${file}"
  else
    patch -p1 -u "${@}" <"${file}"
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  p "${@}"
fi
