# DeepSeek Harness and its terminal interface.
#
# The upstream flake provides the dsh CLI, the dsh-tui bundle, and the Home
# Manager module. The TUI is a managed profile named nix-tui; dsh-tui is a
# wrapper that launches it while plain dsh keeps its normal default. Managed
# profiles restore cordis.patch.yml from Nix on each dsh run, so TUI settings
# made through /settings do not persist. Express them in
# programs.dsh.profiles.tui.patch or change the profile mode to mutable.
{ inputs, ... }:
let
  module =
    { config, pkgs, ... }:
    let
      profile = config.programs.dsh.profiles.tui.materializedName;
      dshTui = pkgs.writeShellApplication {
        name = "dsh-tui";
        text = ''
          exec ${config.home.profileDirectory}/bin/dsh --profile ${profile} "$@"
        '';
      };
    in
    {
      imports = [ inputs.deepseek-harness.homeModules.default ];

      programs.dsh = {
        enable = true;
        profiles.tui = {
          bundles = [ pkgs.dsh.bundles.tui ];
          mode = "managed";
        };
      };

      home.packages = [ dshTui ];
    };
in
{
  den.aspects.dsh = {
    provides.to-users.homeManager = module;
    homeManager = module;
  };
}
