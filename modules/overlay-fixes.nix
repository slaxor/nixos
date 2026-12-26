# Temporary build fixes for nixpkgs regressions; drop once upstream catches up.
{ inputs, ... }:
let
  expires = "20270126";
in
{
  assertions = [
    {
      assertion = inputs.nixpkgs.lastModifiedDate < expires;
      message = "modules/overlay-fixes.nix expired: drop the fixes nixpkgs no longer needs, then move the date.";
    }
  ];

  nixpkgs.overlays = [
    (final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pyfinal: pyprev: {
          hid-parser = pyprev.hid-parser.overridePythonAttrs {
            postPatch = ''
              substituteInPlace pyproject.toml \
                --replace-fail 'flit_core >=3.2,<4' 'flit_core'
            '';
          };
          reuse = pyprev.reuse.overridePythonAttrs (old: {
            outputs = builtins.filter (o: o != "man") old.outputs;
          });
        })
      ];
    })
  ];
}
