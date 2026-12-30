# Aeri, the native YouTube Music client.
#
# Upstream's flake builds from source and covers only Linux. The release
# assets include a Linux binary and a macOS app bundle, so this package wraps
# those instead of compiling Rust. On Linux the binary links WebKitGTK, GTK,
# and ALSA; wrapGAppsHook3 supplies the GStreamer plugins WebKitGTK loads for
# sign-in, and the display, audio, and Vulkan libraries opened at run time sit
# on RPATH.
{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  wrapGAppsHook3,
  _7zz,
  alsa-lib,
  cairo,
  dbus,
  fontconfig,
  gdk-pixbuf,
  glib,
  glib-networking,
  gsettings-desktop-schemas,
  gst_all_1,
  gtk3,
  libGL,
  libsoup_3,
  libx11,
  libxkbcommon,
  libxcursor,
  libxi,
  libxrandr,
  pulseaudio,
  vulkan-loader,
  wayland,
  webkitgtk_4_1,
}:
let
  version = "0.5.2";

  sources = {
    x86_64-linux = {
      file = "aeri-${version}-linux-x86_64.tar.gz";
      hash = "sha256-+iSCQIUZmAAuTzKVOTZZeUpVlS2qeO4ArqKo7AF41E4=";
    };
    aarch64-darwin = {
      file = "aeri-setup-${version}-macos-aarch64.dmg";
      hash = "sha256-Qk/C4WDKvKFn5bb5XV0lNsVsaZZqs2AybpClOGefrqk=";
    };
    x86_64-darwin = {
      file = "aeri-setup-${version}-macos-x86_64.dmg";
      hash = "sha256-97fViTNKpkvIE++wjF3kSTQ3K1WoGg7AobXeB9abbx4=";
    };
  };
  source = sources.${stdenv.hostPlatform.system} or (throw "aeri: unsupported system");

  isDarwin = stdenv.hostPlatform.isDarwin;

  # These libraries are opened with dlopen, so autoPatchelfHook cannot find
  # them from DT_NEEDED and runtimeDependencies puts them on RPATH instead.
  runtimeLibraries = map lib.getLib (
    if isDarwin then
      [ ]
    else
      [
        libGL
        libx11
        libxkbcommon
        libxcursor
        libxi
        libxrandr
        vulkan-loader
        wayland
      ]
  );

  mkDerivation = if isDarwin then stdenvNoCC.mkDerivation else stdenv.mkDerivation;
in
mkDerivation {
  pname = "aeri";
  inherit version;

  src = fetchurl {
    url = "https://github.com/grapedjuice/aeri/releases/download/v${version}/${source.file}";
    inherit (source) hash;
  };

  nativeBuildInputs =
    if isDarwin then
      [ _7zz ]
    else
      [
        autoPatchelfHook
        wrapGAppsHook3
      ];

  buildInputs =
    if isDarwin then
      [ ]
    else
      [
        alsa-lib
        cairo
        dbus
        fontconfig
        gdk-pixbuf
        glib
        glib-networking
        gsettings-desktop-schemas
        gst_all_1.gst-plugins-base
        gst_all_1.gst-plugins-good
        gtk3
        libsoup_3
        stdenv.cc.cc.lib
        webkitgtk_4_1
      ]
      ++ runtimeLibraries;

  runtimeDependencies = runtimeLibraries;

  dontBuild = true;
  dontConfigure = true;
  # Keep the ad-hoc signature on the macOS app bundle untouched.
  dontFixup = isDarwin;

  sourceRoot = if isDarwin then "." else "aeri-${version}-linux-x86_64";

  preFixup = lib.optionalString (!isDarwin) ''
    gappsWrapperArgs+=(
      # Recognize song records with parec when PulseAudio is present.
      --suffix PATH : "${lib.makeBinPath [ pulseaudio ]}"
    )
  '';

  installPhase = if isDarwin then ''
    runHook preInstall
    mkdir -p $out/Applications $out/bin
    cp -R ytm-rs.app $out/Applications/
    ln -s ../Applications/ytm-rs.app/Contents/MacOS/ytm-rs $out/bin/ytm-rs
    runHook postInstall
  '' else ''
    runHook preInstall
    install -Dm755 ytm-rs $out/bin/ytm-rs
    install -Dm644 ytm-rs.desktop $out/share/applications/ytm-rs.desktop
    install -Dm644 ytm-rs.png $out/share/icons/hicolor/256x256/apps/ytm-rs.png
    install -Dm644 LICENSE $out/share/licenses/aeri/LICENSE
    install -Dm644 LICENSE-openssl.txt $out/share/licenses/aeri/LICENSE-openssl.txt
    runHook postInstall
  '';

  meta = {
    description = "Native YouTube Music desktop app";
    homepage = "https://github.com/grapedjuice/aeri";
    changelog = "https://github.com/grapedjuice/aeri/releases/tag/v${version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.attrNames sources;
    mainProgram = "ytm-rs";
  };
}
