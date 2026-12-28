{ pkgs, homeDirectory }:
let
  ghosttyConfig = builtins.replaceStrings
    [ "@NU_COMMAND@" ]
    [ "${pkgs.nushell}/bin/nu --login" ]
    (builtins.readFile ../standalone-linux/config/ghostty/config.ghostty);
in
{
  ".config/niri/config.kdl".text = builtins.readFile ../linux/config/niri/config.kdl;
  ".config/noctalia/config.toml".text = builtins.replaceStrings
    [ "@HOME@" ]
    [ homeDirectory ]
    (builtins.readFile ../standalone-linux/config/noctalia/config.toml);
  ".config/ghostty/config" = {
    text = ghosttyConfig;
    force = true;
  };
  ".config/ghostty/config.ghostty".text = ghosttyConfig;
}
