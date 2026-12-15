# shellcheck shell=bash

PID="${1:-5133}"
GNUPG_DIR="${GNUPGHOME:-${HOME}/.gnupg}"

stop_gpg_pid() {
  local target_pid="$1"
  local cmd

  if ! kill -0 "${target_pid}" 2>/dev/null; then
    return 0
  fi

  cmd="$(ps -p "${target_pid}" -o comm= 2>/dev/null || true)"
  case "${cmd}" in
  gpg | gpg2 | gpg-agent | dirmngr | scdaemon | keyboxd)
    echo "Stopping GnuPG process ${target_pid} (${cmd})..."
    kill -TERM "${target_pid}" 2>/dev/null || true
    sleep 1
    if kill -0 "${target_pid}" 2>/dev/null; then
      kill -KILL "${target_pid}" 2>/dev/null || true
    fi
    ;;
  "")
    ;;
  *)
    echo "PID ${target_pid} is running '${cmd}' (not GnuPG); skipping kill." >&2
    ;;
  esac
}

has_active_gpg_process() {
  local proc_name
  local uid

  uid="$(id -u)"
  for proc_name in gpg gpg2 gpg-agent dirmngr scdaemon keyboxd; do
    if pgrep -u "${uid}" -x "${proc_name}" >/dev/null 2>&1; then
      return 0
    fi
  done

  return 1
}

cleanup_lock_files() {
  local gnupg_dir="$1"

  if has_active_gpg_process; then
    echo "Active GnuPG process still running; leaving lock files intact." >&2
    return 1
  fi

  find "${gnupg_dir}" -name '*.lock' -type f -print -delete
  echo "GnuPG lock cleanup complete for ${gnupg_dir}."
}

main() {
  if [[ ! -d "${GNUPG_DIR}" ]]; then
    echo "GnuPG directory not found: ${GNUPG_DIR}" >&2
    exit 1
  fi

  stop_gpg_pid "${PID}"
  gpgconf --homedir "${GNUPG_DIR}" --kill all 2>/dev/null || true
  cleanup_lock_files "${GNUPG_DIR}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  main
fi
