# Hydra Neo, built from the main branch source pinned as the tack `hydra` input.
# The native Rust/GPUI client is compiled here. The helper files that upstream
# cross-compiles or downloads (Legendary, the Epic prerequisite runner, 7-Zip,
# the overlay libraries, the save-stats parser and the Wine helpers) come from
# the matching v5.0.4 Linux release deb.
{
  lib,
  rustPlatform,
  fetchurl,
  dpkg,
  makeWrapper,
  wrapGAppsHook3,
  pkg-config,
  clang,
  libclang,
  cmake,
  ninja,
  nasm,
  python3,
  perl,
  ffmpeg_8,
  dav1d,
  zlib,
  zstd,
  alsa-lib,
  fontconfig,
  freetype,
  libxkbcommon,
  libx11,
  libxcb,
  wayland,
  vulkan-loader,
  libGL,
  webkitgtk_4_1,
  gtk3,
  libsoup_3,
  dbus,
  openssl,
  pipewire,
  udev,
  libva,
  libvdpau,
  libdrm,
  libgbm,
  libpulseaudio,
  atk,
  gdk-pixbuf,
  glib,
  pango,
  cairo,
  hydraSource,
}:

let
  version = lib.removeSuffix "\n" (builtins.readFile "${hydraSource}/VERSION");

  # The release package supplies the prebuilt helpers. Move this version and
  # commit with the release that upstream publishes next.
  sidecarRelease = "5.0.4";
  sidecarCommit = "b6b6f07";
  sidecarDeb = fetchurl {
    url =
      "https://github.com/hydralauncher/hydra/releases/download/v${sidecarRelease}"
      + "/Hydra-Neo-${sidecarRelease}-${sidecarCommit}-amd64.deb";
    hash = "sha256-L2mGX6+7TYNSfiMZna2b1bwhxv9SdfeW5+ITuBBOyfA=";
  };
in
rustPlatform.buildRustPackage {
  pname = "hydralauncher";
  inherit version;
  src = hydraSource;

  cargoLock = {
    lockFile = "${hydraSource}/Cargo.lock";
    outputHashes = {
      "gpui-ce-0.3.0" = "sha256-/bDRKI8mcIe4RgZnEmiJarLvw/R89FCt4Nb3P28TyIA=";
    };
  };
  cargoBuildFlags = [
    "--package"
    "hydra-gpui"
    "--bin"
    "hydra"
  ];
  doCheck = false;
  doInstallCheck = false;
  dontUseNinjaBuild = true;
  dontUseCmakeConfigure = true;
  dontWrapGApps = true;

  nativeBuildInputs = [
    pkg-config
    clang
    libclang
    cmake
    ninja
    nasm
    python3
    perl
    dpkg
    makeWrapper
    wrapGAppsHook3
  ];

  buildInputs = [
    ffmpeg_8
    (lib.getDev ffmpeg_8)
    (lib.getLib ffmpeg_8)
    dav1d
    zlib
    zstd
    alsa-lib
    fontconfig
    freetype
    libxkbcommon
    libx11
    libxcb
    wayland
    vulkan-loader
    libGL
    webkitgtk_4_1
    gtk3
    libsoup_3
    dbus
    openssl
    pipewire
    udev
    libva
    libvdpau
    libdrm
    libgbm
    libpulseaudio
    atk
    gdk-pixbuf
    glib
    pango
    cairo
  ];

  env = {
    MAIN_VITE_API_URL = "https://hydra-api-us-east-1.losbroxas.org";
    MAIN_VITE_AUTH_URL = "https://auth.hydra.losbroxas.org";
    MAIN_VITE_CHECKOUT_URL = "https://checkout.hydralauncher.gg";
    MAIN_VITE_WEB_URL = "https://app.hydralauncher.gg";
    HYDRA_POSTHOG_TOKEN = "";
    HYDRA_ANALYTICS_CONFIG_URL = "";
    HYDRA_UPDATE_FEED_URL = "";
    HYDRA_UPDATE_PUBLIC_KEY = "";
    HYDRA_UPDATE_RELEASES_URL = "";
    HYDRA_UPDATE_RELEASES_FEED = "off";
    LIBCLANG_PATH = "${libclang.lib}/lib";
  };

  installPhase = ''
    runHook preInstall

    mkdir -p \
      $out/lib/hydra \
      $out/bin \
      $out/share/applications \
      $out/share/icons/hicolor/512x512/apps \
      $out/share/licenses/hydralauncher

    dpkg-deb -x ${sidecarDeb} sidecar-root
    cp -a sidecar-root/opt/hydra-neo/. $out/lib/hydra/

    install -m755 target/x86_64-unknown-linux-gnu/release/hydra $out/lib/hydra/hydra
    install -m755 \
      crates/hydra-torrent/bridge/prebuilt/x64-linux/lib/libhydra_torrent_bridge.so \
      $out/lib/hydra/libhydra_torrent_bridge.so
    install -m755 binaries/umu/umu-run $out/lib/hydra/umu-run
    install -m755 binaries/7zzs $out/lib/hydra/7zzs

    install -Dm644 LICENSE $out/share/licenses/hydralauncher/LICENSE
    install -Dm644 NOTICE $out/share/licenses/hydralauncher/NOTICE
    install -Dm644 resources/icon.png \
      $out/share/icons/hicolor/512x512/apps/hydralauncher.png
    install -Dm644 packaging/linux/hydralauncher.desktop \
      $out/share/applications/hydralauncher.desktop
    substituteInPlace $out/share/applications/hydralauncher.desktop \
      --replace-fail 'Exec=/opt/hydra/hydra %U' "Exec=$out/bin/hydralauncher %U"

    runHook postInstall
  '';

  postFixup = ''
    makeWrapper $out/lib/hydra/hydra $out/bin/hydralauncher \
      "''${gappsWrapperArgs[@]}" \
      --unset LD_LIBRARY_PATH \
      --unset LD_PRELOAD \
      --prefix PATH : /usr/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin \
      --set HYDRA_UMU_PYTHON ${python3}/bin/python3 \
      --set HYDRA_UPDATE_RELEASES_FEED off \
      --set APPIMAGE $out/bin/hydralauncher
  '';

  meta = {
    description = "Game launcher with its own embedded bittorrent client";
    homepage = "https://github.com/hydralauncher/hydra";
    license = lib.licenses.mit;
    mainProgram = "hydralauncher";
    platforms = lib.platforms.linux;
  };
}
