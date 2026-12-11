# shellcheck shell=bash
manifest=${B3_MANIFEST:-b3sums.txt}

# usage prints the synopsis and exits with 2
usage() {
  cat >&2 <<EOF
usage: b3 mk  [dir]           write <dir>/${manifest} (default: .)
       b3 ck  [dir]           verify <dir>/${manifest}, report untracked files
       b3 cmp [-r] <d1> <d2>  compare two trees via their manifests (-r: rehash)
       b3 dup [-s | -p|-l [-0]] [dir...]
                              group files with identical content, shortest path first
                              -s: prefix and sort groups by space wasted by the copies
                              -p: redundant copies only (all but the shortest path per group)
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
  # shellcheck disable=SC2154
  trap 'rm -f -- "${tmp}"' EXIT
  hash_tree . >"${tmp}" || return 1
  mv -- "${tmp}" "${manifest}"
  echo "$(pwd)/${manifest}: $(wc -l <"${manifest}") files"
)

# cmd_ck verifies dir's manifest and lists files on disk that it does not cover; runs in a subshell
cmd_ck() (
  cd "${1:-.}" || exit
  [ -f "${manifest}" ] || die "no ${manifest} in $(pwd)"
  rc=0
  b3sum --check --quiet "${manifest}" || rc=1
  untracked=$(LC_ALL=C comm -13 <(paths <"${manifest}") <(files . | paths) | sed 's/^/UNTRACKED: /')
  if [ -n "${untracked}" ]; then
    printf '%s\n' "${untracked}"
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
  # shellcheck disable=SC2154
  trap 'rm -f -- "${a}" "${b}"' EXIT
  load "$1" >"${a}"
  load "$2" >"${b}"
  diff -u --label "$1/${manifest}" --label "$2/${manifest}" "${a}" "${b}"
  echo "identical: $(wc -l <"${a}") files"
)

# records turns b3sum lines into "hash<TAB>len<TAB>flag<TAB>path"; len orders keepers, flag e marks a b3sum-escaped path
records() {
  awk '{ e = sub(/^\\/, ""); p = substr($0, 67); printf "%s\t%06d\t%s\t%s\n", substr($0, 1, 64), length(p), (e ? "e" : "r"), p }'
}

# select_dups keeps records whose hash repeats, first record per hash is the keeper; mode groups|prune|link picks what is printed
select_dups() {
  awk -F '\t' -v mode="$1" '
    $1 != prev { prev = $1; first = $0; n = 0; next }
    mode == "prune" { print; next }
    mode == "link" { print first; print; next }
    { if (n++ == 0) print first; print }'
}

# decode turns records into NUL-separated "hash path" pairs, undoing b3sum escaping
decode() {
  local line rest path
  while IFS= read -r line; do
    rest=${line#*$'\t'*$'\t'}
    path=${rest#*$'\t'}
    if [[ ${rest%%$'\t'*} == e ]]; then
      printf '%s\0%b\0' "${line%%$'\t'*}" "${path}"
    else
      printf '%s\0%s\0' "${line%%$'\t'*}" "${path}"
    fi
  done
}

# paths_out prints the path of each pair, terminated by term (\n or \0)
paths_out() {
  local term=$1 hash path
  while IFS= read -r -d '' hash && IFS= read -r -d '' path; do
    printf '%s%b' "${path}" "${term}"
  done
}

# group_line prints one group as "hash 'keeper' 'copy'..."; weigh=1 prefixes the bytes wasted by the copies
group_line() {
  local weigh=$1 hash=$2 keeper=$3 count=$4 quoted=$5
  [[ -n ${hash} ]] || return 0
  if [[ ${weigh} -eq 1 ]]; then
    printf '%s ' "$(($(stat -c %s -- "${keeper}") * (count - 1)))"
  fi
  printf '%s%s\n' "${hash}" "${quoted}"
}

# group_lines collects the pairs of each group and prints it via group_line
group_lines() {
  local weigh=$1 hash path prev='' keeper='' quoted='' count=0
  while IFS= read -r -d '' hash && IFS= read -r -d '' path; do
    if [[ ${hash} != "${prev}" ]]; then
      group_line "${weigh}" "${prev}" "${keeper}" "${count}" "${quoted}"
      prev=${hash} keeper=${path} quoted='' count=0
    fi
    quoted+=" ${path@Q}"
    count=$((count + 1))
  done
  group_line "${weigh}" "${prev}" "${keeper}" "${count}" "${quoted}"
}

# by_waste sorts weighed group lines, biggest waste first, and makes the sizes human-readable
by_waste() {
  LC_ALL=C sort -t ' ' -k1,1nr -k2,2 | numfmt -d ' ' --field=1 --to=iec-i --suffix=B --padding=9
}

# format prints groups as one line each (sorted by waste if weigh=1), everything else as plain paths
format() {
  local mode=$1 term=$2 weigh=$3
  if [[ ${mode} != groups ]]; then
    paths_out "${term}"
  elif [[ ${weigh} -eq 1 ]]; then
    group_lines 1 | by_waste
  else
    group_lines 0
  fi
}

# cmd_dup finds non-empty files sharing a hash, keeper is the shortest path per group; runs in a subshell
cmd_dup() (
  mode='groups'
  term='\n'
  weigh=0
  while getopts pl0s opt; do
    case ${opt} in
    p) mode='prune' ;;
    l) mode='link' ;;
    0) term='\0' ;;
    s) weigh=1 ;;
    *) usage ;;
    esac
  done
  shift $((OPTIND - 1))
  [[ ${weigh} -eq 0 || ${mode} == groups ]] || usage
  hash_tree --size +1b . "$@" | records | LC_ALL=C sort -t $'\t' -k1,2 -k4 | select_dups "${mode}" | decode | format "${mode}" "${term}" "${weigh}"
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
