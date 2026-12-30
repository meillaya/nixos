{ den, ... }:
{
  den.aspects.darwin-platform.includes = [
    den.aspects.shared-policy
    den.aspects.darwin-base
    den.aspects.nix-plist-manager
    den.aspects.sops
    den.aspects.darwin-home
    den.aspects.rex
    den.aspects.herdr
    den.aspects.zellij
    den.aspects.omp
    den.aspects.dsh
    den.aspects.aeri
    den.aspects.tern
  ];
}
