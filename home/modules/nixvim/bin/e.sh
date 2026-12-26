# shellcheck shell=bash

socket_for() {
  local dir_hash
  dir_hash=$(printf '%s' "$1" | sha256sum | cut -c1-16)
  printf '%s/e-%s-%s.sock' "${XDG_RUNTIME_DIR:-/tmp}" "${UID}" "${dir_hash}"
}

is_alive() {
  [[ -S "$1" ]] && nvim --server "$1" --remote-expr 1 >/dev/null
}

open_in() {
  local socket=$1 files
  shift
  mapfile -d '' -t files < <(realpath -zms -- "$@")
  exec nvim --server "${socket}" --remote "${files[@]}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  socket=$(socket_for "${PWD}")
  if (($#)) && is_alive "${socket}"; then
    open_in "${socket}" "$@"
  fi
  exec nvim --listen "${socket}" "$@"
fi
