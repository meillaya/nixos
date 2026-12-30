# Aeri native YouTube Music desktop app. The package in pkgs/aeri.nix wraps
# the release binary and macOS app bundle. Every host installs it through this
# aspect; nix-darwin copies the app bundle into /Applications/Nix Apps.
{ ... }:
let
  module =
    { pkgs, ... }:
    {
      home.packages = [ (pkgs.callPackage ../../pkgs/aeri.nix { }) ];
    };
in
{
  den.aspects.aeri = {
    provides.to-users.homeManager = module;
    homeManager = module;

    darwin =
      { pkgs, ... }:
      {
        environment.systemPackages = [ (pkgs.callPackage ../../pkgs/aeri.nix { }) ];
      };
  };
}
