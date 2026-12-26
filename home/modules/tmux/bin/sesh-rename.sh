# shellcheck shell=bash
old_name="${1:?usage: sesh-rename <session>}"
if ! tmux has-session -t "=${old_name}"; then
  read -r -p "only running sessions can be renamed, press enter "
  exit 1
fi
dir="$(tmux display-message -p -t "=${old_name}:" '#{pane_current_path}')"
suggestion="${dir##*/}"
read -r -p "rename '${old_name}' to [${suggestion}]: " new_name
tmux rename-session -t "=${old_name}" "${new_name:-${suggestion}}"
