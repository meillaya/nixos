{ den, ... }:
{
  den.aspects.linux-platform.includes = [
    den.aspects.shared-policy
    den.aspects.nixos-base
    den.aspects.rootless-containers
    den.aspects.sops
    den.aspects.desktop-media
    den.aspects.x86-hardware
    den.aspects.rex
    den.aspects.memoria
    den.aspects.herdr
    den.aspects.zellij
    den.aspects.omp
    den.aspects.dsh
    den.aspects.aeri
    den.aspects.tern
  ];
}
