{
  lib,
  writeShellApplication,
  coreutils,
  gawk,
  mtools,
  openssh,
  wireguard-tools,
  xorriso,
  flake,
  hare,
  targets,
}:
let
  targetNames = lib.concatStringsSep " " (lib.attrNames targets);
  usage = "usage: mk-invite <name> <target> [wifi ssid]; targets: ${targetNames}";

  targetCase = lib.concatStrings (
    lib.mapAttrsToList (name: t: ''
      ${name})
        image=$(nix build --no-link --print-out-paths ${flake}#packages.${t.platform}.invite-${name})/${t.filePath}
        format=${t.format}
        offset=${toString (t.firmwareOffsetMiB or 0)}
        ;;
    '') targets
  );
in
writeShellApplication {
  name = "mk-invite";
  runtimeInputs = [
    coreutils
    gawk
    mtools
    openssh
    wireguard-tools
    xorriso
  ];
  text = ''
    name=''${1:-}
    target=''${2:-}
    ssid=''${3:-}

    [ -n "$name" ] || {
      echo "${usage}" >&2
      exit 1
    }
    case "$target" in
    ${targetCase}*)
      echo "${usage}" >&2
      exit 1
      ;;
    esac

    umask 077
    work=$(mktemp -d)
    registered=0
    finish() {
      local rc=$?
      rm -rf "$work"
      if [ "$rc" -ne 0 ] && [ "$registered" -eq 1 ]; then
        echo "peer invite/$name is registered on ${hare}; remove it with: just invite-done $name" >&2
      fi
    }
    trap finish EXIT

    wg genkey >"$work/key"
    reply=$(ssh ${hare} sudo wg-peers add invite "$name" --pubkey "$(wg pubkey <"$work/key")")
    registered=1
    address=$(awk '$1 == "Address" { print $3 }' <<<"$reply")
    psk=$(awk '$1 == "PresharedKey" { print $3 }' <<<"$reply")
    [ -n "$address" ] && [ -n "$psk" ] || {
      echo "error: unexpected reply from wg-peers: $reply" >&2
      exit 1
    }

    mkdir "$work/files"
    {
      echo "Address = $address"
      echo "PrivateKey = $(cat "$work/key")"
      echo "PresharedKey = $psk"
    } >"$work/files/invite.conf"

    if [ -n "$ssid" ]; then
      read -rsp "WiFi passphrase for $ssid: " passphrase
      echo
      cat >"$work/files/wifi.nmconnection" <<NM
    [connection]
    id=$ssid
    type=wifi
    autoconnect=true

    [wifi]
    mode=infrastructure
    ssid=$ssid

    [wifi-security]
    key-mgmt=wpa-psk
    psk=$passphrase

    [ipv4]
    method=auto

    [ipv6]
    method=auto
    NM
    fi

    umask 022
    case "$format" in
    iso)
      out=invite-$name-$target.iso
      map=()
      for f in "$work/files"/*; do
        map+=(-map "$f" "/$(basename "$f")")
      done
      xorriso -indev "$image" -outdev "$out" "''${map[@]}" -boot_image any replay
      ;;
    sd)
      out=invite-$name-$target.img
      install -m 644 "$image" "$out"
      mcopy -o -i "$out@@$((offset * 1024 * 1024))" "$work/files"/* ::/
      ;;
    esac

    echo "$out: $name at $address"
  '';
}
