# omp coding agent from Stencil Labs. The omp pin follows the upstream
# nix-release branch, whose flake supplies the prebuilt package and Home
# Manager module for Linux and macOS. Both the NixOS and macOS users and the
# standalone home enable it through this aspect.
{ inputs, ... }:
let
  module =
    { ... }:
    {
      imports = [ inputs.omp.homeManagerModules.default ];

      programs.omp.enable = true;
    };
in
{
  den.aspects.omp = {
    provides.to-users.homeManager = module;
    homeManager = module;
  };
}
