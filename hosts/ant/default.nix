{ lib, modulesPath, ... }:
{
  imports = [
    "${modulesPath}/installer/sd-card/sd-image-aarch64.nix"
    ../../modules/invite-tunnel.nix
  ];

  invite.dir = "/boot/firmware";
  boot.supportedFilesystems.zfs = lib.mkForce false;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  networking.hostName = "ant";
  time.timeZone = "Europe/Berlin";
  i18n.defaultLocale = "de_DE.UTF-8";

  hardware.enableRedistributableFirmware = true;
  networking.networkmanager.enable = true;

  services.xserver = {
    enable = true;
    desktopManager.xfce.enable = true;
  };
  services.displayManager = {
    defaultSession = "xfce";
    autoLogin = {
      enable = true;
      user = "anna";
    };
  };

  programs = {
    nm-applet.enable = true;
    firefox = {
      enable = true;
      languagePacks = [ "de" ];
    };
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
  };
  users.users.root.openssh.authorizedKeys.keys = import ../../users/slash-keys.nix;
}
