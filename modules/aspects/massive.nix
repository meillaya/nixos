{ den, inputs, ... }:
{
  den.aspects.massive =
    { home, ... }:
    {
      includes = [
        den.aspects.mei
        den.aspects.rootless-containers-standalone
        den.aspects.noctalia
        den.aspects.luciole
        den.aspects.rubylight
        den.aspects.nightjar
        den.aspects.desktop-media
        den.aspects.memoria
      ];
      homeManager = import ../standalone-linux/home-manager.nix {
        inherit inputs;
        inherit (home) userName homeDirectory;
      };
    };
}
