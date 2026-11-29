#!/usr/bin/env bash
# shellcheck shell=bash
set -uo pipefail

base_dir="/etc/wireguard"
peers_dir="${base_dir}/peers"
users_db="${base_dir}/users"
networks_db="${base_dir}/networks"
iface=wg0
endpoint=wg.m11s.de:51820

help() {
  cat >&2 <<'USAGE'
usage: wg-peers <command> [args]
  add     <user> <device> [--pubkey <key>] [subnet ...]
                                         add peer; without --pubkey generate keys and
                                         a client config, with it print Address and PSK
  del     <user> <device>                remove peer
  addr    <user> <device>                print the peer's WG address
  list    [user]                         list peers
  useradd <user> <subnet>                add user with WG subnet
  netadd  <subnet> <label>               register LAN network
  netdel  <subnet>                       remove LAN network
  netlist                                list LAN networks
  load                                   load all peers + routes (postSetup)
  setup <user>                           setup files and directories for the user
USAGE
}

die() {
  echo "error: $*" >&2
  exit 1
}

server_pubkey() { wg show "${iface}" public-key; }

user_subnet() {
  grep "^${1} " "${users_db}" | awk '{print $2}' || die "unknown user: ${1}"
}

taken_ips() {
  local dir="${peers_dir}/${1}"
  [[ -d "${dir}" ]] || return 0
  grep -rh "^AllowedIPs" "${dir}/" | allowed_ips | grep '/32$' | cut -d/ -f1
}

ip_to_int() {
  local a b c d
  IFS='.' read -r a b c d <<<"${1}"
  echo $(((a << 24) | (b << 16) | (c << 8) | d))
}

int_to_ip() {
  echo "$(((${1} >> 24) & 255)).$(((${1} >> 16) & 255)).$(((${1} >> 8) & 255)).$((${1} & 255))"
}

subnet_range() {
  # outputs: <start_int> <end_int>
  local net prefix net_int mask
  IFS='/' read -r net prefix <<<"${1}"
  net_int=$(ip_to_int "${net}")
  mask=$(((0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF))
  local start=$((net_int & mask))
  echo "${start} $((start + (1 << (32 - prefix)) - 1))"
}

subnets_overlap() {
  local s1_start s1_end s2_start s2_end
  read -r s1_start s1_end <<<"$(subnet_range "${1}")"
  read -r s2_start s2_end <<<"$(subnet_range "${2}")"
  ((s1_start <= s2_end && s2_start <= s1_end))
}

check_network_collisions() {
  local subnet=${1}
  local skip_subnet=${2:-}
  local existing label owner owned

  if [[ -f "${networks_db}" ]]; then
    while read -r existing label; do
      [[ "${existing}" == "#"* || -z "${existing}" ]] && continue
      [[ "${existing}" == "${skip_subnet}" ]] && continue
      if subnets_overlap "${subnet}" "${existing}"; then
        die "collision: ${subnet} overlaps with ${existing} (${label})"
      fi
    done <"${networks_db}"
  fi

  while read -r owner owned; do
    [[ "${owner}" == "#"* || -z "${owner}" ]] && continue
    [[ -n "${owned}" ]] || die "malformed line in ${users_db}: '${owner}'"
    if subnets_overlap "${subnet}" "${owned}"; then
      die "collision: ${subnet} overlaps with WG peer subnet ${owned} (user: ${owner})"
    fi
  done <"${users_db}"
}

client_allowed_ips() {
  local allowed="10.13.0.0/24" subnet
  [[ -f "${networks_db}" ]] && while read -r subnet _; do
    [[ "${subnet}" == "#"* || -z "${subnet}" ]] && continue
    allowed="${allowed}, ${subnet}"
  done <"${networks_db}"
  echo "${allowed}"
}

next_ip() {
  local subnet=${1}
  shift
  local net prefix net_int mask network broadcast i candidate taken_ip skip
  IFS='/' read -r net prefix <<<"${subnet}"
  net_int=$(ip_to_int "${net}")
  mask=$(((0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF))
  network=$((net_int & mask))
  broadcast=$((network + (1 << (32 - prefix)) - 1))
  for ((i = network + 1; i < broadcast; i++)); do
    candidate=$(int_to_ip "${i}")
    skip=0
    for taken_ip in "$@"; do
      [[ "${taken_ip}" == "${candidate}" ]] && skip=1 && break
    done
    [[ "${skip}" -eq 1 ]] || {
      echo "${candidate}"
      return 0
    }
  done
  die "subnet ${subnet} exhausted"
}

allowed_ips() {
  sed -n 's/^AllowedIPs *= *//p' | tr ',' '\n' | tr -d ' ' | grep -v '^$'
}

peer_wg_ip() {
  allowed_ips <"${1}" | grep '/32$' | head -1 | cut -d/ -f1
}

peer_extra_subnets() {
  allowed_ips <"${1}" | grep -v -e '/32$' -e '/128$'
}

add_routes() {
  local gw
  gw=$(peer_wg_ip "${1}")
  [[ -n "${gw}" ]] || return 0
  while IFS= read -r subnet; do
    ip route replace "${subnet}" via "${gw}" dev "${iface}" metric 1000
    echo "route: ${subnet} via ${gw} metric 1000"
  done < <(peer_extra_subnets "${1}")
}

del_routes() {
  local subnet
  while IFS= read -r subnet; do
    if [[ -n "$(ip route show "${subnet}" dev "${iface}")" ]]; then
      ip route del "${subnet}" dev "${iface}"
      echo "route removed: ${subnet}"
    fi
  done < <(peer_extra_subnets "${1}")
}

cmd_load() {
  local confs pk f
  confs=$(find "${peers_dir}" -name '*.conf' -exec cat {} +)
  while IFS= read -r pk; do
    grep -qF "${pk}" <<<"${confs}" || wg set "${iface}" peer "${pk}" remove
  done < <(wg show "${iface}" peers)
  [[ -n "${confs}" ]] && wg addconf "${iface}" <(printf '%s\n' "${confs}")
  while IFS= read -r f; do
    add_routes "${f}"
  done < <(find "${peers_dir}" -name '*.conf')
}

cmd_add() {
  local user=${1:?usage: wg-peers add <user> <device> [--pubkey <key>] [extra-subnet ...]}
  local device=${2:?usage: wg-peers add <user> <device> [--pubkey <key>] [extra-subnet ...]}
  shift 2

  local pubkey="" privkey=""
  local -a extra=()
  while (($#)); do
    case "${1}" in
    --pubkey)
      pubkey=${2:?--pubkey needs a key}
      shift 2
      ;;
    *)
      extra+=("${1}")
      shift
      ;;
    esac
  done

  local dir="${peers_dir}/${user}"
  local conf="${dir}/${device}.conf"
  [[ ! -f "${conf}" ]] || die "peer already exists: ${user}/${device}"
  mkdir -p "${dir}"

  local subnet
  subnet=$(user_subnet "${user}")

  mapfile -t taken < <(taken_ips "${user}")
  local ip
  ip=$(next_ip "${subnet}" "${taken[@]+"${taken[@]}"}")

  if [[ -z "${pubkey}" ]]; then
    privkey=$(wg genkey)
    pubkey=$(echo "${privkey}" | wg pubkey)
  fi

  local psk allowed_ips s
  psk=$(wg genpsk)
  allowed_ips="${ip}/32"
  for s in "${extra[@]+"${extra[@]}"}"; do
    allowed_ips="${allowed_ips}, ${s}"
  done

  install -m 600 /dev/null "${conf}"
  cat >"${conf}" <<CONF
[Peer]
# device=${device}
PublicKey = ${pubkey}
PresharedKey = ${psk}
AllowedIPs = ${allowed_ips}
CONF

  wg addconf "${iface}" "${conf}"
  add_routes "${conf}"

  if [[ -z "${privkey}" ]]; then
    echo "Address = ${ip}/32"
    echo "PresharedKey = ${psk}"
    return 0
  fi

  local client_allowed
  client_allowed=$(client_allowed_ips)

  local client_conf
  client_conf=$(
    cat <<CCNF

# save this — private key is not stored on the server

[Interface]
Address = ${ip}/32
PrivateKey = ${privkey}

[Peer]
PublicKey = $(server_pubkey)
PresharedKey = ${psk}
AllowedIPs = ${client_allowed}
Endpoint = ${endpoint}
PersistentKeepalive = 25
CCNF
  )
  echo "${client_conf}"
  echo ""
  echo "${client_conf}" | qrencode -t ansiutf8
}

cmd_del() {
  local user=${1:?usage: wg-peers del <user> <device>}
  local device=${2:?usage: wg-peers del <user> <device>}
  local conf="${peers_dir}/${user}/${device}.conf"
  [[ -f "${conf}" ]] || die "no such peer: ${user}/${device}"

  local pubkey
  pubkey=$(grep "PublicKey" "${conf}" | awk '{print $3}')

  del_routes "${conf}"
  rm "${conf}"
  wg set "${iface}" peer "${pubkey}" remove
  echo "removed ${user}/${device}"
}

cmd_addr() {
  local user=${1:?usage: wg-peers addr <user> <device>}
  local device=${2:?usage: wg-peers addr <user> <device>}
  local conf="${peers_dir}/${user}/${device}.conf"
  [[ -f "${conf}" ]] || die "no such peer: ${user}/${device}"
  peer_wg_ip "${conf}"
}

cmd_list() {
  local found=0 f
  local -a confs=("${peers_dir}"/*/*.conf)
  [[ -z "${1:-}" ]] || confs=("${peers_dir}/${1}"/*.conf)
  for f in "${confs[@]}"; do
    [[ -f "${f}" ]] || continue
    found=1
    local user device ip pubkey
    user=$(basename "$(dirname "${f}")")
    device=$(basename "${f}" .conf)
    ip=$(peer_wg_ip "${f}")
    pubkey=$(grep "PublicKey" "${f}" | awk '{print $3}')
    printf "%-12s %-16s %-16s %s\n" "${user}" "${device}" "${ip}" "${pubkey:0:8}…"
  done
  ((found)) || echo "no peers found"
}

cmd_useradd() {
  local user=${1:?usage: wg-peers useradd <user> <subnet>}
  local subnet=${2:?usage: wg-peers useradd <user> <subnet>}
  grep -q "^${user} " "${users_db}" && die "user already exists: ${user}"
  check_network_collisions "${subnet}"
  echo "${user} ${subnet}" >>"${users_db}"
  mkdir -p "${peers_dir}/${user}"
  echo "added user ${user} → ${subnet}"
}

cmd_netadd() {
  local subnet=${1:?usage: wg-peers netadd <subnet> <label>}
  local label=${2:?usage: wg-peers netadd <subnet> <label>}
  check_network_collisions "${subnet}"
  touch "${networks_db}"
  echo "${subnet} ${label}" >>"${networks_db}"
  echo "added network ${subnet} (${label})"

  local f
  while IFS= read -r f; do
    peer_extra_subnets "${f}" | grep -qxF "${subnet}" || continue
    add_routes "${f}"
    break
  done < <(find "${peers_dir}" -name '*.conf')
}

cmd_netdel() {
  local subnet=${1:?usage: wg-peers netdel <subnet>}
  [[ -f "${networks_db}" ]] || die "no networks defined"
  grep -q "^${subnet} " "${networks_db}" || die "network not found: ${subnet}"
  grep -v "^${subnet} " "${networks_db}" >"${networks_db}.tmp"
  mv "${networks_db}.tmp" "${networks_db}"
  if ip route del "${subnet}" dev "${iface}"; then
    echo "route removed: ${subnet}"
  else
    echo "no live route for ${subnet}"
  fi
  echo "removed network ${subnet}"
}

cmd_netlist() {
  local subnet label
  [[ -f "${networks_db}" ]] || {
    echo "no networks defined"
    return 0
  }
  while read -r subnet label; do
    [[ "${subnet}" == "#"* || -z "${subnet}" ]] && continue
    printf "%-20s %s\n" "${subnet}" "${label}"
  done <"${networks_db}"
}

cmd_setup() {
  [ ${#} == 1 ] || (help && exit 1)
  mkdir -p "${peers_dir}"
  if ! (grep "^${1} " "${users_db}"); then

    echo "${1} 10.13.0.128/28" >>"${users_db}"

  fi
  touch "${networks_db}"
}

main() {
  [ "$(id -u)" -eq 0 ] || exec sudo "$0" "$@"

  case "${1:-}" in
  load) cmd_load ;;
  add) cmd_add "${@:2}" ;;
  del) cmd_del "${@:2}" ;;
  addr) cmd_addr "${@:2}" ;;
  list) cmd_list "${@:2}" ;;
  useradd) cmd_useradd "${@:2}" ;;
  netadd) cmd_netadd "${@:2}" ;;
  netdel) cmd_netdel "${@:2}" ;;
  netlist) cmd_netlist ;;
  setup) cmd_setup "${@:2}" ;;
  *)
    help
    exit 1
    ;;
  esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  set -e
  main "$@"
fi
