{ pkgs, ... }:
{
  imports = [
    ../modules/fastfetch.nix
    ../modules/kubernetes
    ../modules/mail.nix
    ../modules/b3
  ];

  home.packages = [ pkgs.python3 ];
}
