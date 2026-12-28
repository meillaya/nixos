{ den, ... }:
{
  den.aspects.workstation-role-linux.includes = [
    den.aspects.linux-platform
    den.aspects.niri
    den.aspects.noctalia
    den.aspects.luciole
    den.aspects.rubylight
    den.aspects.nightjar
    den.aspects.linux-desktop
  ];
}
