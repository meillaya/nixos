{
  description = "MeiNixOS live ISO and installer, built from the real workstation profile";

  inputs = {
    # The parent fleet owns every pin: its inputs come from .tack, which travels
    # with the path input, so the distro declares no second pin. Before tack this
    # needed an explicit nixpkgs pin plus a follows, because a path input does
    # not carry its own lock and the whole fleet input graph was re-resolved
    # here.
    # The personal flake is the source of the real workstation profile. The
    # NixOS configuration below extends nixosConfigurations.remembrance rather
    # than duplicating a distro-only role chain.
    nixos-config = {
      url = "path:..";
    };
  };

  outputs = { self, nixos-config, ... }:
    let
      system = "x86_64-linux";
      base = nixos-config.nixosConfigurations.remembrance;
      pkgs = base.pkgs;

      installed = base.extendModules {
        modules = [
          ./modules/base.nix
          ./modules/installed.nix
        ];
      };

      live = base.extendModules {
        modules = [
          ./modules/base.nix
          ./modules/live.nix
        ];
      };

      installerConfig = live.extendModules {
        modules = [
          ./modules/installer.nix
          {
            distro.installer.enable = true;
            distro.installer.installedSystem = "/run/not-used";
            distro.installer.flakeSource = "/run/not-used";
          }
        ];
      };

      installedToplevel = installed.config.system.build.toplevel;

      # The end-to-end installer check cold-boots the installed system, and the
      # nixpkgs test driver can only drive a guest through the virtio-console
      # backdoor. So the check installs the real profile plus that standard
      # test instrumentation. The ISO and every real install keep using the
      # pristine `installed` closure above.
      installedTest = installed.extendModules {
        modules = [
          # pkgs.path, not a flake input: the distro may stop declaring one and
          # take the fleet pin from nixos-config instead.
          "${pkgs.path}/nixos/modules/testing/test-instrumentation.nix"
          ./tests/installed-test-profile.nix
        ];
      };

      installedTestToplevel = installedTest.config.system.build.toplevel;

      # The live profile with the real prebuilt system and flake source baked
      # into the installer wrapper, so the check installs what the ISO installs.
      installerTestConfig = live.extendModules {
        modules = [
          ./modules/installer.nix
          {
            distro.installer.enable = true;
            distro.installer.installedSystem = "${installedTestToplevel}";
            distro.installer.flakeSource = "${nixos-config}";
          }
        ];
      };

      iso = live.extendModules {
        modules = [
          ./modules/iso.nix
          ./modules/installer.nix
          {
            distro.installer.enable = true;
            distro.installer.installedSystem = "${installedToplevel}";
            distro.installer.flakeSource = "${nixos-config}";
            environment.etc."nixos-config".source = nixos-config;
            isoImage.storeContents = [ installedToplevel ];
          }
        ];
      };
    in
    {
      nixosConfigurations = {
        inherit installed live;
      };

      isoConfig.live = iso;
      iso.live = iso.config.system.build.isoImage;

      checks.${system} = {
        config-eval =
          assert (import ./tests/config-eval.nix {
            inherit self live installed iso;
          }) == "distro-config-eval=PASS";
          pkgs.runCommand "distro-config-eval" { } ''
            touch "$out"
          '';

        installer-disk-vm = import ./tests/installer-disk-vm.nix {
          inherit pkgs;
          liveConfig = installerConfig;
        };

        # Slow sibling of installer-disk-vm: installs the prebuilt system to a
        # blank disk, then cold-boots the installed disk in a second VM.
        installer-installs-and-boots = import ./tests/installer-installs-and-boots.nix {
          inherit pkgs;
          liveConfig = installerTestConfig;
          installedToplevel = installedTestToplevel;
        };
      };

      formatter.${system} = pkgs.nixfmt-rfc-style;
    };
}
