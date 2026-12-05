# Rex, the terminal multiplexer from Superlogical. The rex pin packages the
# published release binary for each system and provides a Home Manager module.
# The module installs the CLI, the xterm-rex terminfo entry, and the ssh guard
# that keeps TERM=xterm-rex from reaching hosts without that entry.
#
# This aspect uses the to-users provider route, so the NixOS workstations and
# the macOS host install it through their users' Home Manager profiles.
#
# The NixOS workstations also run the personal server as a systemd user unit,
# the same server `rex server install` sets up on a distribution. On macOS the
# Rex app owns the server, and the module fails evaluation if services.rex is
# enabled there, so the server option stays off on that platform.
{ inputs, ... }:
let
  module = { pkgs, ... }: {
    imports = [ inputs.rex.homeManagerModules.default ];

    programs.rex.enable = true;

    services.rex.enable = pkgs.stdenv.hostPlatform.isLinux;
  };
in
{
  den.aspects.rex.provides.to-users.homeManager = module;
}
