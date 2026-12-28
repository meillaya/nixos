# Tern terminal from Stencil Labs.
#
# Upstream publishes a self-contained archive per platform. The Linux binary
# links only glibc and the C++ runtime; display, audio and web view libraries
# are opened at run time, so the Linux package adds their store paths to
# RPATH. The macOS archive holds the signed Tern.app bundle, and the `tern`
# command links to its executable.
{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  alsa-lib,
  libGL,
  libX11,
  libXcursor,
  libXext,
  libXfixes,
  libXi,
  libXrandr,
  libXrender,
  libpulseaudio,
  libxcb,
  libxkbcommon,
  libxshmfence,
  pipewire,
  unzip,
  vulkan-loader,
  wayland,
  webkitgtk_4_1,
}:

let
  sources = {
    x86_64-linux = {
      asset = "linux-x86_64";
      extension = "tar.gz";
      hash = "sha256-f8yho0RAT8ktccT6MmWPC/2yqGMHGTrukiwvLpYdKvs=";
    };
    aarch64-linux = {
      asset = "linux-arm64";
      extension = "tar.gz";
      hash = "sha256-HNh6Zi6EsqPaIFR/8qndx6199c4/DrvV2hl5KvnNhXY=";
    };
    aarch64-darwin = {
      asset = "macos-arm64";
      extension = "zip";
      hash = "sha256-gNQnpl3Ase03F6DwQAQ9XaGOQMSpJtWiKFGY8Gt9JIQ=";
    };
    x86_64-darwin = {
      asset = "macos-x86_64";
      extension = "zip";
      hash = "sha256-yLFO5CgPpahKhEOLv4FI8JGloXMP/MdvJo+SYV3GYso=";
    };
  };
  source = sources.${stdenv.hostPlatform.system} or (throw "tern: unsupported system");

  # Tern opens these with dlopen on Linux, so autoPatchelfHook cannot discover
  # them from DT_NEEDED; runtimeDependencies puts every one on RPATH instead.
  runtimeLibraries = map lib.getLib [
    alsa-lib
    libGL
    libX11
    libXcursor
    libXext
    libXfixes
    libXi
    libXrandr
    libXrender
    libpulseaudio
    libxcb
    libxkbcommon
    libxshmfence
    pipewire
    vulkan-loader
    wayland
    webkitgtk_4_1
  ];

  mkDerivation =
    if stdenv.hostPlatform.isDarwin then
      stdenvNoCC.mkDerivation
    else
      stdenv.mkDerivation;
in
mkDerivation (finalAttrs: {
  pname = "tern";
  version = "1.0.6";

  src = fetchurl {
    url = "https://github.com/stencil-hq/tern/releases/download/v${finalAttrs.version}/Tern-${finalAttrs.version}-${source.asset}.${source.extension}";
    inherit (source) hash;
  };

  nativeBuildInputs =
    lib.optionals stdenv.hostPlatform.isDarwin [ unzip ]
    ++ lib.optionals (!stdenv.hostPlatform.isDarwin) [ autoPatchelfHook ];

  buildInputs = lib.optionals (!stdenv.hostPlatform.isDarwin) (
    [ stdenv.cc.cc.lib ] ++ runtimeLibraries
  );

  runtimeDependencies = lib.optionals (!stdenv.hostPlatform.isDarwin) runtimeLibraries;

  dontBuild = true;
  # Keep the signed macOS app bundle untouched; Linux needs fixup for patchelf.
  dontFixup = stdenv.hostPlatform.isDarwin;

  unpackPhase = ''
    runHook preUnpack
    mkdir source
    ${if stdenv.hostPlatform.isDarwin then ''unzip -q "$src" -d source'' else ''tar -xzf "$src" -C source''}
    runHook postUnpack
  '';

  sourceRoot = "source";

  installPhase = if stdenv.hostPlatform.isDarwin then ''
    runHook preInstall
    mkdir -p $out/Applications $out/bin
    cp -R Tern.app $out/Applications/
    ln -s ../Applications/Tern.app/Contents/MacOS/tern $out/bin/tern
    runHook postInstall
  '' else ''
    runHook preInstall
    install -Dm755 tern/tern $out/lib/tern/tern
    install -Dm644 tern/LICENSE $out/lib/tern/LICENSE
    install -Dm644 tern/THIRD-PARTY-NOTICES.txt $out/lib/tern/THIRD-PARTY-NOTICES.txt
    mkdir -p $out/bin
    ln -s ../lib/tern/tern $out/bin/tern
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/tern" --version | grep -F "${finalAttrs.version}"
    runHook postInstallCheck
  '';

  meta = {
    description = "Terminal with the workspace wired in";
    homepage = "https://github.com/stencil-hq/tern";
    changelog = "https://github.com/stencil-hq/tern/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = lib.attrNames sources;
    mainProgram = "tern";
  };
})
