{ lib, ... }:
let
  cacheDir = "/data/sccache";
in
{
  systemd.tmpfiles.rules = [ "d ${cacheDir} 0750 slash slash -" ];

  home-manager.users.slash.home.sessionVariables = {
    SCCACHE_DIR = cacheDir;
    SCCACHE_CACHE_SIZE = lib.mkForce "50G";
  };
}
