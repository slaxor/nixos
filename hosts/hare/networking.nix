{
  pkgs,
  lib,
  config,
  ...
}:
let
  hare = import ./address.nix;
  hub = import ./wg-hub.nix;
  inviteSubnet = hub.invite.subnet;
  inviteAdmins = builtins.concatStringsSep ", " hub.invite.admins;
  wgPeers = pkgs.writeShellApplication {
    name = "wg-peers";
    runtimeInputs = [
      pkgs.wireguard-tools
      pkgs.iproute2
      pkgs.gawk
      pkgs.gnused
      pkgs.qrencode
    ];
    text = builtins.readFile ./wg-peers.sh;
  };
in
{
  environment.systemPackages = [
    wgPeers
    pkgs.nftables
    pkgs.nftrace
  ];

  systemd.tmpfiles.rules = [
    "d /etc/wireguard/peers 0700 root root -"
  ];

  security.sudo.extraRules = [
    {
      users = [ "slash" ];
      commands = [
        {
          command = "/run/current-system/sw/bin/wg-peers";
          options = [ "NOPASSWD" ];
        }
        {
          command = "${lib.getExe wgPeers}";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # sops: keep wg/key, drop the per-user psk secrets after migration
  sops.secrets."wg/key" = { };

  networking = {
    firewall.enable = false; # disable the iptables-based firewall
    nftables = {
      enable = true;
      flushRuleset = false;
      extraDeletions = ''
        table inet filter
        delete table inet filter
      '';
      ruleset = ''
        table inet filter {
          chain input {
            type filter hook input priority 0; policy drop;
            ct state established,related accept
            iifname "lo" accept
            ip saddr ${inviteSubnet} drop
            iifname "wg0" accept
            iifname "cilium_*" accept
            ip6 nexthdr icmpv6 accept
            udp dport 51820 accept
            tcp dport 22 accept
            tcp dport { 25, 143 } accept
            tcp dport { 80, 443 } accept
            tcp dport 7881 accept # livekit (mpk8s m11s/livekit)
            udp dport 50100-50200 accept # livekit media
            iifname "wg0" accept
            ip saddr 10.42.0.0/16 accept
            ip saddr 10.43.0.0/16 accept
            tcp dport { 6443, 12000 } drop
            icmp type echo-request accept
            ip protocol icmp accept
          }

          chain forward {
            type filter hook forward priority 0;
            ip saddr ${inviteSubnet} ct state established,related accept
            ip saddr { ${inviteAdmins} } ip daddr ${inviteSubnet} accept
            ip saddr ${inviteSubnet} drop
            ip daddr ${inviteSubnet} drop
            iifname "wg0" oifname "wg0" accept
          }

          chain forward {
            type filter hook forward priority 0; policy accept;
          }

          chain output {
            type filter hook output priority 0; policy accept;
          }
        }
      '';
    };
    networkmanager.enable = false;
    useDHCP = false;
    interfaces = {
      ${hare.interface} = {
        ipv4.addresses = [ { inherit (hare.ipv4) address prefixLength; } ];
        ipv6.addresses = [ { inherit (hare.ipv6) address prefixLength; } ];
      };
    };

    nameservers = [ "127.0.0.1" ];

    wireguard.interfaces.wg0 = {
      ips = [ "10.13.0.1/24" ];
      listenPort = 51820;
      privateKeyFile = config.sops.secrets."wg/key".path;
      postSetup = ''
        ip link set wg0 txqueuelen 5000
        ${wgPeers}/bin/wg-peers load
      '';
      peers = [ ];
    };

    defaultGateway = {
      address = hare.ipv4.gateway;
      inherit (hare) interface;
    };

    defaultGateway6 = {
      address = hare.ipv6.gateway;
      inherit (hare) interface;
    };
  };
}
