# Tern terminal from Stencil Labs. The package in pkgs/tern.nix wraps the
# published Linux and macOS release binaries. Both the NixOS and macOS users
# and the standalone home install it through this aspect.
{ ... }:
let
  module =
    { pkgs, ... }:
    {
      home.packages = [ (pkgs.callPackage ../../pkgs/tern.nix { }) ];
    };
in
{
  den.aspects.tern = {
    provides.to-users.homeManager = module;
    homeManager = module;
  };
}
