# shellcheck shell=bash
manifest=${B3_MANIFEST:-b3sums.txt}

# usage prints the synopsis and exits with 2
usage() {
  cat >&2 <<EOF
usage: b3 mk  [dir]           write <dir>/${manifest} (default: .)
       b3 ck  [dir]           verify <dir>/${manifest}, report untracked files
       b3 cmp [-r] <d1> <d2>  compare two trees via their manifests (-r: rehash)
       b3 dup [-p|-l] [-0] [dir...]
                              group files with identical content
                              -p: redundant copies only (all but the first path per group)
                              -l: "keeper copy" pairs, for xargs -n2 ln/cp
                              -0: NUL-terminated paths, for xargs -0
env:   B3_MANIFEST            manifest name (default: b3sums.txt)
EOF
  exit 2
}

# die prints a message to stderr and exits with 1
die() {
  echo "b3: $*" >&2
  exit 1
}

# files lists regular files incl. hidden and ignored ones, never manifests or .git internals; args go to fd
files() {
  fd --hidden --no-ignore --type f --exclude "${manifest}*" --exclude .git "$@"
}

# hash_tree prints "<hash>  <path>" sorted by path; args go to fd
hash_tree() {
  files "$@" -X b3sum | LC_ALL=C sort -k2
}

# paths prints manifest/file paths without hash and leading ./, sorted
paths() {
  sed -e 's/^[0-9a-f]\{64\}  //' -e 's|^\./||' | LC_ALL=C sort
}

# cmd_mk writes a fresh manifest for dir, atomically; runs in a subshell
cmd_mk() (
  cd "${1:-.}" || exit
  tmp=${manifest}.$$
  trap 'rm -f "$tmp"' EXIT
  hash_tree . >"${tmp}"
  mv "${tmp}" "${manifest}"
  echo "$(pwd)/${manifest}: $(wc -l <"${manifest}") files"
)

# cmd_ck verifies dir's manifest and lists files on disk that it does not cover; runs in a subshell
cmd_ck() (
  cd "${1:-.}" || exit
  [ -f "${manifest}" ] || die "no ${manifest} in $(pwd)"
  rc=0
  b3sum --check --quiet "${manifest}" || rc=1
  listed=$(mktemp)
  trap 'rm -f "$listed"' EXIT
  paths <"${manifest}" >"${listed}"
  untracked=$(files . | paths | LC_ALL=C comm -13 "${listed}" -)
  if [ -n "${untracked}" ]; then
    echo "${untracked}" | sed 's/^/UNTRACKED: /'
    rc=1
  fi
  [ "${rc}" -eq 0 ] && echo "$(pwd): OK, $(wc -l <"${manifest}") files"
  return "${rc}"
)

# normalise strips the leading ./ from paths and sorts by path
normalise() {
  sed 's|^\(\\\{0,1\}[0-9a-f]\{64\}  \)\./|\1|' | LC_ALL=C sort -k2
}

# load prints dir's manifest, creating it if missing or recreate=1; read-only dirs are hashed without writing
load() {
  if [ "${recreate}" -eq 0 ] && [ -f "$1/${manifest}" ]; then
    cat "$1/${manifest}"
  elif [ -w "$1" ]; then
    cmd_mk "$1" >&2
    cat "$1/${manifest}"
  else
    echo "b3: $1 is read-only, hashing without writing ${manifest}" >&2
    (cd "$1" && hash_tree .)
  fi | normalise
}

# cmd_cmp diffs the manifests of two trees by relative path; runs in a subshell
cmd_cmp() (
  recreate=0
  while getopts r opt; do
    case ${opt} in
    r) recreate=1 ;;
    *) usage ;;
    esac
  done
  shift $((OPTIND - 1))
  [ $# -eq 2 ] || usage
  a=$(mktemp)
  b=$(mktemp)
  trap 'rm -f "$a" "$b"' EXIT
  load "$1" >"${a}"
  load "$2" >"${b}"
  diff -u --label "$1/${manifest}" --label "$2/${manifest}" "${a}" "${b}"
  echo "identical: $(wc -l <"${a}") files"
)

# records turns b3sum lines into "hash<TAB>flag<TAB>path"; flag e marks a b3sum-escaped path
records() {
  awk '{ e = sub(/^\\/, ""); print substr($0, 1, 64) "\t" (e ? "e" : "r") "\t" substr($0, 67) }'
}

# select_dups keeps records whose hash repeats; mode groups|prune|link picks what is printed
select_dups() {
  awk -F '\t' -v mode="$1" '
    function rest(r) { return substr(r, 66) }
    $1 != prev { prev = $1; first = $0; n = 0; next }
    mode == "groups" { if (n++ == 0) { if (groups++) print ""; print first } print; next }
    mode == "prune" { print rest($0); next }
    { print rest(first); print rest($0) }'
}

# emit decodes "flag<TAB>path" records, terminating each path with term (\n or \0)
emit() {
  local term=$1 line path
  while IFS= read -r line; do
    path=${line#*$'\t'}
    if [[ ${line%%$'\t'*} == e ]]; then
      printf '%b' "${path}" "${term}"
    else
      printf '%s%b' "${path}" "${term}"
    fi
  done
}

# format prints groups as b3sum lines, everything else as decoded paths
format() {
  if [[ $1 == groups ]]; then
    awk -F '\t' '$0 == "" { print; next } { print ($2 == "e" ? "\\" : "") $1 "  " substr($0, 68) }'
  else
    emit "$2"
  fi
}

# cmd_dup finds non-empty files sharing a hash, keeper is the first path per group; runs in a subshell
cmd_dup() (
  mode=groups
  term='\n'
  while getopts pl0 opt; do
    case ${opt} in
    p) mode=prune ;;
    l) mode=link ;;
    0) term='\0' ;;
    *) usage ;;
    esac
  done
  shift $((OPTIND - 1))
  hash_tree --size +1b . "$@" | records | LC_ALL=C sort -t $'\t' -k1,1 -k3 | select_dups "${mode}" | format "${mode}" "${term}"
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -euo pipefail
  [ $# -gt 0 ] || usage
  cmd=$1
  shift
  case ${cmd} in
  mk) cmd_mk "$@" ;;
  ck) cmd_ck "$@" ;;
  cmp) cmd_cmp "$@" ;;
  dup) cmd_dup "$@" ;;
  *) usage ;;
  esac
fi
