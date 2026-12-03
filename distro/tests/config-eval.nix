{
  self,
  live,
  installed,
  iso,
}:
let
  variantNames = [
    "installed-remembrance-plain"
    "installed-remembrance-luks"
    "installed-antagony-plain"
    "installed-antagony-luks"
  ];
  variants = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = self.nixosConfigurations.${name};
    }) variantNames
  );
  variantToplevels = map (
    name: builtins.unsafeDiscardStringContext "${variants.${name}.config.system.build.toplevel}"
  ) variantNames;
  storeContents = map builtins.unsafeDiscardStringContext iso.config.isoImage.storeContents;
  packageName = package: package.pname or package.name or (builtins.baseNameOf (toString package));
  hasPackages =
    names: packages:
    let
      present = map packageName packages;
    in
    builtins.all (name: builtins.elem name present) names;
in
assert
  builtins.all (name: builtins.elem name (builtins.attrNames self.nixosConfigurations)) (
    [
      "installed"
      "live"
    ] ++ variantNames
  );

# The four variants are the real workstation profiles of their hosts; the only
# difference between plain and encrypted is the initrd LUKS device.
assert variants."installed-remembrance-plain".config.networking.hostName == "remembrance";
assert variants."installed-remembrance-luks".config.networking.hostName == "remembrance";
assert variants."installed-antagony-plain".config.networking.hostName == "antagony";
assert variants."installed-antagony-luks".config.networking.hostName == "antagony";
assert variants."installed-antagony-luks".config.boot.initrd.luks.devices.nixroot.device == "/dev/disk/by-label/NIXCRYPT";
assert variants."installed-remembrance-luks".config.boot.initrd.luks.devices.nixroot.device == "/dev/disk/by-label/NIXCRYPT";
assert !(variants."installed-remembrance-plain".config.boot.initrd.luks.devices ? nixroot);
assert !(variants."installed-antagony-plain".config.boot.initrd.luks.devices ? nixroot);
assert builtins.length (builtins.attrNames (builtins.groupBy (path: path) variantToplevels)) == 4;

# The installed profile is the real workstation configuration, including the
# host identity and the personal system services. This is what makes the first
# boot the named host instead of a neutral install.
assert installed.config.programs.niri.enable;
assert installed.config.programs.noctalia.enable;
assert installed.config.services.greetd.enable;
assert installed.config.services.displayManager.noctalia-greeter.enable;
assert installed.config.services.displayManager.noctalia-greeter.settings.session.default == "Niri";
assert !installed.config.services.xserver.displayManager.lightdm.enable;
assert installed.config.home-manager.users.mei.programs.nushell.enable;
assert hasPackages [ "obsidian" ] installed.config.home-manager.users.mei.home.packages;

# The installed system keeps the shared label contract, encrypted or not.
assert builtins.all (
  name:
  let
    config = variants.${name}.config;
  in
  config.fileSystems."/".device == "/dev/disk/by-label/NIXROOT"
  && config.fileSystems."/".fsType == "btrfs"
  && builtins.elem "subvol=@root" config.fileSystems."/".options
  && config.fileSystems."/boot".device == "/dev/disk/by-label/NIXBOOT"
  && config.fileSystems."/nix".neededForBoot
) variantNames;
assert installed.config.networking.hostName == "remembrance";
assert installed.config.system.stateVersion == "21.05";
assert installed.config.time.timeZone == "America/New_York";
assert installed.config.services.tailscale.enable;
assert installed.config.services.syncthing.enable;
assert installed.config.users.users.mei.openssh.authorizedKeys.keys != [ ];
assert installed.config.users.mutableUsers;
assert installed.config.services.openssh.enable;

# The live profile keeps the personal configuration off the medium.
assert live.config.fileSystems."/".device == "tmpfs";
assert !(live.config.my.storage.labels.enable);
assert live.config.networking.hostName == "meinix-live";
assert live.config.system.stateVersion == "21.05";
assert live.config.time.timeZone == "UTC";
assert live.config.i18n.defaultLocale == "en_US.UTF-8";
assert live.config.console.keyMap == "us";
assert !live.config.services.tailscale.enable;
assert !live.config.services.syncthing.enable;
assert live.config.users.users.mei.openssh.authorizedKeys.keys == [ ];
assert live.config.users.users.root.openssh.authorizedKeys.keys == [ ];
assert live.config.services.greetd.settings.initial_session.user == "mei";
assert builtins.match ".*niri-session.*" live.config.services.greetd.settings.initial_session.command != null;
assert live.config.users.users.mei.initialHashedPassword == "";
assert !live.config.services.openssh.enable;
assert !live.config.boot.loader.systemd-boot.enable;

# ISO contract: all four installed toplevels travel on the medium, and the
# installer packages carry the cryptsetup the disk phase needs.
assert iso.config.isoImage.volumeID == "MEINIX_LIVE";
assert iso.config.isoImage.makeEfiBootable;
assert iso.config.isoImage.makeUsbBootable;
assert iso.config.system.nixos.variant_id == "live";
assert builtins.all (toplevel: builtins.elem toplevel storeContents) variantToplevels;
assert hasPackages [
  "nixos-install-tui"
  "nixos-install-gui"
  "cryptsetup"
] iso.config.environment.systemPackages;
assert iso.lib.hasInfix "spawn-at-startup \"nixos-install-gui\""
  iso.config.home-manager.users.mei.home.file.".config/niri/config.kdl".text;

"distro-config-eval=PASS"
