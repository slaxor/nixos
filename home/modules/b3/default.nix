{ pkgs, ... }:
let
  b3 = pkgs.writeShellApplication {
    name = "b3";
    runtimeInputs = with pkgs; [ b3sum fd coreutils diffutils gnused gawk ];
    text = builtins.readFile ./b3.sh;
  };
  pause = ''; printf "[enter] "; read -r _'';
  each = sub: ''for d in "$@"; do b3 ${sub} "$d"; done'';
  key = k: cmd: desc: {
    on = [ "b" k ];
    run = "shell --block --confirm '${cmd}'";
    inherit desc;
  };
in
{
  home.packages = [ b3 ];

  programs.yazi.keymap.mgr.prepend_keymap = [
    (key "m" (each "mk" + pause) "b3: write manifest in hovered/selected dirs")
    (key "c" (each "ck" + pause) "b3: verify hovered/selected dirs")
    (key "=" (''b3 cmp "$1" "$2"'' + pause) "b3: compare two selected dirs")
    (key "+" (''b3 cmp -r "$1" "$2"'' + pause) "b3: compare two selected dirs, rehash")
    (key "d" ''b3 dup "$@" | less'' "b3: duplicates in hovered/selected dirs")
  ];
}
