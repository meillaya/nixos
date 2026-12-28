# Rubylight game-streaming host for Linux.
#
# Upstream ships one Debian package for Linux x86_64. This derivation unpacks
# that release package, keeps the installed-host layout the binary expects
# ($out/lib/rubylight beside $out/share/rubylight), and patches the desktop
# entries and Vulkan layer to the Nix store. The updater marker file is left
# out on purpose: Rubylight refuses in-app updates outside /usr/lib/rubylight,
# so package updates stay with the flake.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  dpkg,
  alsa-lib,
  dbus,
  libdrm,
  libei,
  libgbm,
  libGL,
  libopus,
  libpulseaudio,
  libva,
  libx11,
  libxcursor,
  libxext,
  libxfixes,
  libxi,
  libxkbcommon,
  libxrandr,
  libdecor,
  pipewire,
  sdl3,
  sqlite,
  udev,
  vulkan-loader,
  wayland,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "rubylight";
  version = "8.1.6";

  src = fetchurl {
    url = "https://github.com/RamazanKara/Rubylight/releases/download/v${finalAttrs.version}/rubylight-${finalAttrs.version}-linux-x86_64.deb";
    hash = "sha256-UnFlvJE5hwdZtHrX5/JRng2GNIXsAD5QRliIH18CZ3U=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    dpkg
  ];
  buildInputs = [
    libdrm
    libva
    libgbm
    pipewire
    sqlite
    stdenv.cc.cc.lib
    udev
  ];
  runtimeDependencies = [
    alsa-lib
    dbus
    libgbm
    libGL
    libdecor
    libei
    libopus
    libpulseaudio
    libx11
    libxcursor
    libxext
    libxfixes
    libxi
    libxkbcommon
    libxrandr
    sdl3
    udev
    vulkan-loader
    wayland
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --fsys-tarfile "$src" | tar -x --no-same-owner
    runHook postUnpack
  '';

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin $out/lib $out/share
    cp -r usr/lib/rubylight $out/lib/rubylight
    cp usr/lib/librubylight_linux_limiter.so $out/lib/
    rm $out/lib/rubylight/package

    install -Dm755 usr/bin/rubylight-mcp $out/bin/rubylight-mcp
    ln -s ../lib/rubylight/butterpollo $out/bin/rubylight
    ln -s ../lib/rubylight/butterpollo-start $out/bin/rubylight-start

    install -Dm644 usr/lib/modules-load.d/rubylight.conf $out/lib/modules-load.d/rubylight.conf
    install -Dm644 usr/lib/udev/rules.d/60-rubylight-input.rules $out/lib/udev/rules.d/60-rubylight-input.rules
    install -Dm644 usr/lib/systemd/user/rubylight.service $out/lib/systemd/user/rubylight.service
    install -Dm644 usr/lib/systemd/user/rubylight-boot.target $out/lib/systemd/user/rubylight-boot.target

    cp -r usr/share/rubylight $out/share/rubylight
    cp -r usr/share/licenses $out/share/licenses
    cp -r usr/share/doc $out/share/doc
    cp -r usr/share/icons $out/share/icons
    cp -r usr/share/applications $out/share/applications
    cp -r usr/share/vulkan $out/share/vulkan

    substituteInPlace $out/share/applications/rubylight.desktop \
      --replace-fail /usr/bin/rubylight-start $out/bin/rubylight-start
    substituteInPlace $out/share/applications/rubylight-host.desktop \
      --replace-fail /usr/lib/rubylight/butterpollo $out/lib/rubylight/butterpollo
    substituteInPlace $out/share/vulkan/implicit_layer.d/VkLayer_rubylight_limiter.json \
      --replace-fail '"library_path": "librubylight_linux_limiter.so"' \
      '"library_path": "'$out'/lib/librubylight_linux_limiter.so"'

    runHook postInstall
  '';

  meta = {
    description = "Game-streaming host for Nightjar, Moonlight and web browsers";
    homepage = "https://github.com/RamazanKara/Rubylight";
    changelog = "https://github.com/RamazanKara/Rubylight/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "rubylight";
  };
})
