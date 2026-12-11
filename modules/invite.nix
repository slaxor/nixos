{ lib, ... }:
{
  imports = [ ./invite-tunnel.nix ];

  hardware.enableRedistributableFirmware = true;
  networking.networkmanager.enable = true;

  environment.loginShellInit = ''
    if [ "$(tty)" = /dev/tty1 ]; then
      echo "Waiting for the network / Warte auf das Netzwerk ..."
      while ! nm-online -q -t 30; do
        nmtui-connect
      done
      echo "Online. Sascha takes it from here. / Sascha übernimmt jetzt."
    fi
  '';

  services.getty.helpLine = lib.mkForce ''

    Nothing to do here: Sascha connects to this computer remotely.
    Hier ist nichts zu tun: Sascha verbindet sich aus der Ferne.
  '';
}
