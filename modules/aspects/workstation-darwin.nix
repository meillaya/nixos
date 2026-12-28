{ den, ... }:
{
  den.aspects.workstation-role-darwin.includes = [
    den.aspects.darwin-platform
    den.aspects.nightjar
    den.aspects.darwin-dock
  ];
}
