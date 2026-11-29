{
  config,
  lib,
  pkgs,
  ...
}:
let
  hub = import ../hosts/hare/wg-hub.nix;
  keyFile = "${config.invite.dir}/invite.conf";
  wifiFile = "${config.invite.dir}/wifi.nmconnection";

  inviteUp = pkgs.writeShellApplication {
    name = "invite-up";
    runtimeInputs = with pkgs; [
      coreutils
      gawk
      iproute2
      wireguard-tools
    ];
    text = ''
      if [ ! -f ${keyFile} ]; then
        echo "no ${keyFile}, staying offline" >&2
        exit 0
      fi

      field() {
        awk -v k="$1" '$1 == k { print $3; exit }' ${keyFile}
      }

      install -d -m 700 /run/invite
      field PrivateKey >/run/invite/key
      field PresharedKey >/run/invite/psk

      [ -d /sys/class/net/invite ] || ip link add invite type wireguard
      wg set invite \
        private-key /run/invite/key \
        peer ${hub.publicKey} \
        preshared-key /run/invite/psk \
        endpoint ${hub.endpoint} \
        allowed-ips ${hub.network} \
        persistent-keepalive 25
      ip address replace "$(field Address)" dev invite
      ip link set invite up
      ip route replace ${hub.network} dev invite
    '';
  };
in
{
  options.invite.dir = lib.mkOption {
    type = lib.types.str;
    description = "Directory on the boot medium holding invite.conf and wifi.nmconnection.";
  };

  config = {
    hardware.enableRedistributableFirmware = true;
    networking.networkmanager.enable = true;
    environment.systemPackages = [ pkgs.wireguard-tools ];

    systemd.services.invite-wifi = {
      description = "WiFi profile from the boot medium";
      wantedBy = [ "NetworkManager.service" ];
      before = [ "NetworkManager.service" ];
      unitConfig.RequiresMountsFor = [ config.invite.dir ];
      serviceConfig.Type = "oneshot";
      script = ''
        if [ -f ${wifiFile} ]; then
          install -D -m 600 ${wifiFile} /run/NetworkManager/system-connections/invite.nmconnection
        fi
      '';
    };

    systemd.services.invite = {
      description = "WireGuard tunnel to hare";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];
      unitConfig.RequiresMountsFor = [ config.invite.dir ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        Restart = "on-failure";
        RestartSec = 10;
        ExecStart = lib.getExe inviteUp;
      };
    };

    services.getty.helpLine = lib.mkForce ''

      Nothing to do here: Sascha connects to this computer remotely.
      Hier ist nichts zu tun: Sascha verbindet sich aus der Ferne.

      No network cable? Type nmtui and press Enter to pick a WiFi.
      Kein Netzwerkkabel? nmtui eingeben, Enter drücken und ein WLAN wählen.
    '';
  };
}
