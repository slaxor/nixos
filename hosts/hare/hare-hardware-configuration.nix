{
  config,
  lib,
  modulesPath,
  ...
}:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "ahci"
    "nvme"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ "kvm-intel" ];
  boot.extraModulePackages = [ ];

  fileSystems."/" = {
    device = "/dev/mapper/root";
    fsType = "ext4";
  };

  boot.initrd.luks.devices."root".device = "/dev/disk/by-uuid/c9594a77-a71f-45ff-900d-b5218b43ef40";

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/f914ea4c-e21f-4f3b-b4b5-c86fdcf4c0d5";
    fsType = "ext4";
  };

  fileSystems."/home" = {
    device = "/dev/mapper/data";
    fsType = "ext4";
  };

  boot.initrd.luks.devices."data".device = "/dev/disk/by-uuid/d5da6cc5-3825-4e6e-ae94-6352996bd381";

  fileSystems."/var" = {
    device = "/dev/mapper/dump";
    fsType = "ext4";
  };

  boot.initrd.luks.devices."dump".device = "/dev/disk/by-uuid/65b0c52e-3813-41e2-b8e9-61d7a7c815b3";

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 16 * 1024;
    }
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
