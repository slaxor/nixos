# this is currently just a bag of dogfood I don't yet know what to do with
{ pkgs, ... }:
let
  gurk-rs = pkgs.gurk-rs.overrideAttrs (old: {
    buildInputs = (old.buildInputs or [ ]) ++ [
      pkgs.sqlite
      pkgs.sqlcipher
    ];
  });
in
{
  home.packages = with pkgs; [
    alsa-utils
    asciiquarium-transparent
    bsdgames
    graphviz-nox
    gurk-rs
    imagemagick
    libqalculate
    lilypond
    mermaid-cli
    miller # data manipulation for csv,json etc.
    nh
    qrencode
    screenkey
    # rtl-sdr
    # dump1090-fa
    # soapysdr-with-plugins
    signal-cli
    timidity
    tinymist
    typst
    udiskie
    # toot
    tut
    stu
    s3fs
    s3proxy
  ];
}
