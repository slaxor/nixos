{ lib, ... }:
{
  imports = [
    # Core
    ./base.nix
    ./nix.nix
    ./network
    ./dnsmasq
    # ./ipblackhole.nix
    ./polkit.nix
    ./udev.nix
    ./local-pki.nix
    ./overlay-fixes.nix

    # GUI
    ./fonts.nix
    ./greetd.nix
    ./sway.nix
    ./xkb.nix

    # Services
    ./audio.nix
    # ./docker
    ./libvirt.nix
    ./podman
    ./postgresql.nix
    ./printing.nix

    # Packages & Utils
    ./utils.nix
    ./wireshark.nix
    ./yazi.nix
  ];
  nixpkgs.config = {
    allowUnfreePredicate =
      pkg:
      builtins.elem (lib.getName pkg) [
        "barbar.nvim"
        "diagram.nvim"
        "nrf-udev"
        "pico"
        "steam"
        "steam-unwrapped"
        "steam-original"
        "steam-run"
        "unrar"
      ];
    segger-jlink.acceptLicense = true;
    systemd.user.services.xdg-desktop-portal = {
      wants = [ "xdg-desktop-portal-gtk.service" ];
      after = [ "xdg-desktop-portal-gtk.service" ];
    };
  };
}
