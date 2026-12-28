# Nightjar Moonlight client.
#
# The client runs on the Linux hosts and the macOS host. The Linux package
# carries the desktop entry, icons and Steam Controller hidraw udev rule; the
# macOS package carries the universal Nightjar.app bundle.
{ den, ... }:
let
  module =
    { pkgs, ... }:
    let
      nightjar =
        if pkgs.stdenv.hostPlatform.isDarwin then
          pkgs.callPackage ../../pkgs/nightjar-macos.nix { }
        else
          pkgs.callPackage ../../pkgs/nightjar.nix { };
    in
    {
      home.packages = [ nightjar ];
    };
in
{
  den.aspects.nightjar = {
    provides.to-users.homeManager = module;
    homeManager = module;

    nixos =
      { pkgs, ... }:
      {
        services.udev.packages = [ (pkgs.callPackage ../../pkgs/nightjar.nix { }) ];
      };

    darwin =
      { pkgs, ... }:
      {
        environment.systemPackages = [ (pkgs.callPackage ../../pkgs/nightjar-macos.nix { }) ];
      };
  };
}
