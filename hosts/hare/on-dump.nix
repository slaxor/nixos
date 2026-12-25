{ lib, ... }:
{
  fileSystems =
    lib.genAttrs
      [
        "/var/lib/borg-k3s-images"
        "/var/lib/borg-pvc-copies"
        "/var/lib/borg-sqlite-dumps"
        "/var/lib/rancher/k3s/storage"
      ]
      (path: {
        device = "/dump${path}";
        fsType = "none";
        options = [ "bind" ];
        depends = [ "/dump" ];
      });
}
