# Rex, the terminal multiplexer from Superlogical. The official rex pin
# supplies the server on Linux and the official client on macOS. The Linux
# hosts use Rex Rune as their client and run the official rex package behind
# their systemd user service. The upstream Home Manager module owns the
# service, terminfo entry, and ssh guard, while this aspect selects the client
# package per platform.
#
# This aspect uses both routes: the to-users provider supplies the NixOS and
# macOS users, and the direct payload supplies the standalone massive home.
{ inputs, ... }:
let
  module =
    { config, pkgs, lib, ... }:
    let
      isLinux = pkgs.stdenv.hostPlatform.isLinux;
      system = pkgs.stdenv.hostPlatform.system;
      rexPackage = inputs.rex.packages.${system}.rex;
    in
    {
      imports = [ inputs.rex.homeManagerModules.default ];

      programs.rex = {
        enable = true;
        package = if isLinux then null else rexPackage;
      };

      services.rex = {
        enable = isLinux;
        package = rexPackage;
      };

      # The module only writes Rex's terminfo entry and ssh guard while
      # programs.rex.package is set. Linux keeps both from the server package
      # without putting the official CLI on PATH beside Rex Rune.
      home.file = lib.mkIf isLinux {
        ".terminfo/x/xterm-rex".source = "${rexPackage}/share/terminfo/x/xterm-rex";
        ".terminfo/78/xterm-rex".source = "${rexPackage}/share/terminfo/x/xterm-rex";
        ".terminfo/r/rex".source = "${rexPackage}/share/terminfo/r/rex";
        ".terminfo/72/rex".source = "${rexPackage}/share/terminfo/r/rex";
      };

      programs.ssh.includes = lib.mkIf isLinux [
        "${config.home.homeDirectory}/.config/rex/ssh_config"
        "${rexPackage}/share/rex/ssh_config.d/50-rex.conf"
      ];

      home.packages = lib.optionals isLinux [
        inputs.rex-rune.packages.${system}.default
      ];
    };
in
{
  den.aspects.rex = {
    provides.to-users.homeManager = module;
    homeManager = module;
  };
}
