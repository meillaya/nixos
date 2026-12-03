{
  description = "MeiNixOS live ISO and installer, built from the real workstation profile";

  inputs = {
    # The parent fleet owns every pin: its inputs come from .tack, which travels
    # with the path input, so the distro declares no second pin. Before tack this
    # needed an explicit nixpkgs pin plus a follows, because a path input does
    # not carry its own lock and the whole fleet input graph was re-resolved
    # here.
    # The personal flake is the source of the real workstation profile. The
    # NixOS configuration below extends nixosConfigurations.<host> rather than
    # duplicating a distro-only role chain.
    nixos-config = {
      url = "path:..";
    };
  };

  outputs = { self, nixos-config, ... }:
    let
      system = "x86_64-linux";

      # The two installed hosts. Their configurations are the real workstation
      # profiles, so the first boot of an install is the named host.
      hosts = {
        remembrance = nixos-config.nixosConfigurations.remembrance;
        antagony = nixos-config.nixosConfigurations.antagony;
      };
      pkgs = hosts.remembrance.pkgs;
      lib = pkgs.lib;

      # Four installed variants: {remembrance, antagony} x {plain, luks}. The
      # plain and encrypted systems differ only in the boot configuration; the
      # disk layout (LUKS container, btrfs label) is the installer's job. Store
      # dedup makes carrying all four cheap: the hosts differ only in hostname.
      variants = {
        plain = [ ];
        luks = [ ./modules/encrypted.nix ];
      };
      installedFor = host: variant:
        hosts.${host}.extendModules {
          modules = [
            ./modules/base.nix
            ./modules/installed.nix
          ] ++ variants.${variant};
        };
      installedConfigs = lib.mapAttrs
        (host: _: lib.genAttrs (lib.attrNames variants) (variant: installedFor host variant))
        hosts;

      # The default profile, kept for the config check and for anyone who
      # points at nixosConfigurations.installed.
      installed = installedConfigs.remembrance.plain;

      installedToplevels = lib.mapAttrs
        (host: configs: lib.mapAttrs
          (_: config: "${config.config.system.build.toplevel}")
          configs)
        installedConfigs;
      installedToplevelList = lib.concatLists (lib.mapAttrsToList (_: configs: lib.attrValues configs) installedToplevels);
      # The installer wrapper receives this map and picks the variant the
      # operator chose. JSON, because it crosses from Nix into the shell wrapper
      # and then into install.py.
      installedSystems = builtins.toJSON installedToplevels;

      live = hosts.remembrance.extendModules {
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
            distro.installer.installedSystems = installedSystems;
            distro.installer.flakeSource = "/run/not-used";
          }
        ];
      };

      # The end-to-end installer check cold-boots the installed system, and the
      # nixpkgs test driver can only drive a guest through the virtio-console
      # backdoor. So the checks install the real profile plus that standard
      # test instrumentation. The ISO and every real install keep using the
      # pristine variants above.
      testConfigs = lib.mapAttrs
        (host: configs: lib.mapAttrs
          (_: config: config.extendModules {
            modules = [
              # pkgs.path, not a flake input: the distro may stop declaring one
              # and take the fleet pin from nixos-config instead.
              "${pkgs.path}/nixos/modules/testing/test-instrumentation.nix"
              ./tests/installed-test-profile.nix
            ];
          })
          configs)
        installedConfigs;
      testToplevels = lib.mapAttrs
        (host: configs: lib.mapAttrs (_: config: "${config.config.system.build.toplevel}") configs)
        testConfigs;
      testSystems = builtins.toJSON testToplevels;

      # The live profile used by the installer checks: the real prebuilt (test)
      # systems and flake source baked into the installer wrapper, so the check
      # installs what the ISO installs.
      installerTestConfig = live.extendModules {
        modules = [
          ./modules/installer.nix
          {
            distro.installer.enable = true;
            distro.installer.installedSystems = testSystems;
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
            distro.installer.installedSystems = installedSystems;
            distro.installer.flakeSource = "${nixos-config}";
            environment.etc."nixos-config".source = nixos-config;
            # All four installed systems travel on the medium; the installer
            # copies the one the operator selected.
            isoImage.storeContents = installedToplevelList;
          }
        ];
      };

      # The four installed outputs, named installed-<host>-<variant>, plus the
      # alias `installed` for the default remembrance plain profile.
      variantOutputs = lib.listToAttrs (lib.concatLists (lib.mapAttrsToList
        (host: configs: lib.mapAttrsToList
          (variant: config: {
            name = "installed-${host}-${variant}";
            value = config;
          })
          configs)
        installedConfigs));
    in
    {
      nixosConfigurations = {
        inherit installed live;
      } // variantOutputs;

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
        # blank disk, then cold-boots the installed disk in a second VM. One
        # plain run and one encrypted run; the encrypted one opens the disk
        # in the initrd with the passphrase the installer formatted it with.
        installer-installs-and-boots = import ./tests/installer-installs-and-boots.nix {
          inherit pkgs;
          liveConfig = installerTestConfig;
          installedToplevel = testToplevels.remembrance.plain;
          host = "remembrance";
          encrypted = false;
          luksPassword = "";
        };

        installer-installs-and-boots-antagony-encrypted = import ./tests/installer-installs-and-boots.nix {
          inherit pkgs;
          liveConfig = installerTestConfig;
          installedToplevel = testToplevels.antagony.luks;
          host = "antagony";
          encrypted = true;
          luksPassword = "e2e-luks-passphrase";
        };
      };
    };
}
