# Nightjar desktop client for Linux.
#
# The release tarball carries the Moonlight-protocol client, its desktop entry,
# icons, proprietary-media FFmpeg libraries and the Steam Controller udev rule.
# autoPatchelfHook patches the prebuilt binary and the bundled libraries; the
# runtimeDependencies cover libraries SDL3 and PyroWave dlopen at run time.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  dbus,
  libdecor,
  libdrm,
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
  libxscrnsaver,
  libxtst,
  pipewire,
  udev,
  vulkan-loader,
  wayland,
}:

let
  sources = {
    x86_64-linux = {
      arch = "x86_64";
      hash = "sha256-IgOsAnzzSq2EEtYM1PUvp4Ct/EMKzVQWGHNQxU8EPe4=";
    };
    aarch64-linux = {
      arch = "aarch64";
      hash = "sha256-BZ0wJoiUvvALOXxXWYa7+c59zJNGqUOIhuZ5SUN2rQY=";
    };
  };
  source = sources.${stdenv.hostPlatform.system} or (throw "nightjar-desktop: unsupported system");
in
stdenv.mkDerivation (finalAttrs: {
  pname = "nightjar-desktop";
  version = "8.1.6";

  src = fetchurl {
    url = "https://github.com/RamazanKara/nightjar/releases/download/v${finalAttrs.version}/nightjar-desktop-${finalAttrs.version}-linux-${source.arch}.tar.gz";
    inherit (source) hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [
    alsa-lib
    dbus
    libGL
    libdecor
    libdrm
    libopus
    libpulseaudio
    libva
    libx11
    libxcursor
    libxext
    libxfixes
    libxi
    libxkbcommon
    libxrandr
    libxscrnsaver
    libxtst
    pipewire
    stdenv.cc.cc.lib
    udev
    vulkan-loader
    wayland
  ];
  # Optional SDL features: the PowerVR EGL-ES library and Steam's user
  # storage bridge. Both stay off when the library is absent.
  autoPatchelfIgnoreMissingDeps = [
    "libGLES_CM.so.1"
    "libsteam_api.so"
  ];
  # Opened at run time by SDL3 and the PyroWave decoder.
  runtimeDependencies = [
    alsa-lib
    libdecor
    libpulseaudio
    libx11
    libxext
    libxkbcommon
    pipewire
    udev
    vulkan-loader
    wayland
  ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/opt $out/bin $out/lib/udev/rules.d
    cp -r . $out/opt/nightjar
    mv $out/opt/nightjar/share $out/share
    mv $out/opt/nightjar/udev/*.rules $out/lib/udev/rules.d/
    rm -r $out/opt/nightjar/udev $out/opt/nightjar/usb $out/opt/nightjar/flatpak
    # On an NVIDIA GPU running nouveau, Nightjar's Vulkan video path can pick
    # that GPU and hang its kernel driver. Keep it on OpenGL and VA-API there.
    makeWrapper $out/opt/nightjar/nightjar $out/bin/nightjar \
      --run '
        if [ -d /sys/bus/pci/drivers/nouveau ]; then
          export NIGHTJAR_VULKAN_VIDEO=0
          export NIGHTJAR_VAAPI_VULKAN_MAP=0
        fi
      '
    runHook postInstall
  '';

  meta = {
    description = "Moonlight-protocol game-streaming client";
    homepage = "https://github.com/RamazanKara/nightjar";
    changelog = "https://github.com/RamazanKara/nightjar/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.attrNames sources;
    mainProgram = "nightjar";
  };
})
