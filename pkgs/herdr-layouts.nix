# Community layouts, themes, and mods for the Herdr desktop app.
#
# Herdr loads images and hot reloads mods only from real files under its app
# home, so the Home Manager aspect copies this tree into ~/.config/herdr-app
# instead of linking it. Layouts bring their own previews and some bring
# fonts, backgrounds, or helper modules. The app's keys.json stays user-owned;
# activation merges the missing sections from the key file built here.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  jq,
  rsync,
}:

let
  lisa = fetchFromGitHub {
    owner = "billyhunt";
    repo = "herdr-lisa";
    rev = "a7555bc32f2807cd8a132e96e21f75bb5e3c0d08";
    hash = "sha256-/WFEjimCLbY1xYOB8zv8x+l5ZgSEMUHDL73MT5nH5K8=";
  };

  kaiju = fetchFromGitHub {
    owner = "Jiqize";
    repo = "herdr-kaiju";
    rev = "00ea243ec21d6dae4d8d6dbeb01d2f2a2afb237a";
    hash = "sha256-6CylKIFgR9LysFjIrg3E9U6tdlCv4xueALTx6uPpxKc=";
  };

  orrery = fetchFromGitHub {
    owner = "isaacin42";
    repo = "herdr-layouts";
    rev = "73bf616382d6b5c0ae5f73edf3cd122c4f51cda9";
    hash = "sha256-3zitaorrfVNM58Q0PiNtL/Iq7TnygzmAqk7P/4R4t0I=";
  };

  t3 = fetchFromGitHub {
    owner = "JinJieBeWater";
    repo = "herdr-t3";
    rev = "c329f3aea8d8c501a9ac93b65fc1d84763ff0f43";
    hash = "sha256-SyHcCIEDDxchC7zyWU6MRvElF4H/b9czAVv3wDnfmZw=";
  };

  powertools = fetchFromGitHub {
    owner = "stefanoginella";
    repo = "herdr-powertools";
    rev = "044d10d6dd30eca6675072d926757368a66eaf01";
    hash = "sha256-QZZuuxEHmDMpMtd8P7h5Uaxylr2q4YUoDDPlktpupEM=";
  };

  worldOfCodecraft = fetchFromGitHub {
    owner = "kevinpardo";
    repo = "world-of-codecraft";
    rev = "6c5b65b75eafb78dd906cdccfebabdd262ac9f28";
    hash = "sha256-xUrhZDVmnFGZJJKS5LDiyTw2+vB01lKmgJeoSPeRNJ0=";
  };
in

stdenvNoCC.mkDerivation {
  pname = "herdr-layouts";
  version = "0-unstable-2026-12-28";

  dontUnpack = true;
  nativeBuildInputs = [
    jq
    rsync
  ];

  installPhase = ''
    runHook preInstall

    app=$out/share/herdr-app
    licenses=$out/share/licenses/herdr-layouts
    install -d "$app/layouts" "$app/themes" "$app/mods" "$app/fonts" \
      "$app/backgrounds" "$app/lisa-kit" "$licenses"

    # Mods carry test helpers and editor-only files the installers leave out.
    # Herdr writes gpui-kit.d.ts and jsconfig.json itself.
    copy_mod() {
      src="$1"
      name="$2"
      install -d "$app/mods/$name"
      rsync -aL --delete \
        --exclude=gpui-kit.d.ts \
        --exclude=jsconfig.json \
        --exclude='*.test.*' \
        --exclude='check*.cjs' \
        --exclude='.DS_Store' \
        "$src/" "$app/mods/$name/"
      chmod -R u+w "$app/mods/$name"
    }

    # Lisa ships two layouts from one design system. Its mods import a copy of
    # lisa-kit/lisa.js beside each main.js, and the fonts and background live
    # at the app home root.
    install -m0644 \
      ${lisa}/lisa/layouts/lisa.json \
      ${lisa}/lisa/layouts/lisa.png \
      ${lisa}/lisa/layouts/lisa-airbrush.json \
      ${lisa}/lisa/layouts/lisa-airbrush.png \
      "$app/layouts/"
    install -m0644 \
      ${lisa}/lisa/themes/lisa-day.json \
      ${lisa}/lisa/themes/lisa-dusk.json \
      "$app/themes/"
    rsync -a ${lisa}/lisa/fonts/ "$app/fonts/"
    rsync -a ${lisa}/lisa/backgrounds/ "$app/backgrounds/"
    install -m0644 ${lisa}/lisa/lisa-kit/lisa.js "$app/lisa-kit/lisa.js"
    for mod in ${lisa}/lisa/mods/*; do
      name=$(basename "$mod")
      copy_mod "$mod" "$name"
      install -m0644 ${lisa}/lisa/lisa-kit/lisa.js "$app/mods/$name/lisa.js"
    done

    install -m0644 \
      ${kaiju}/layouts/kaiju.json \
      ${kaiju}/layouts/kaiju.svg \
      "$app/layouts/"
    install -m0644 \
      ${kaiju}/themes/kaiju.json \
      ${kaiju}/themes/kaiju-night.json \
      "$app/themes/"
    copy_mod ${kaiju}/mods/kaiju kaiju

    install -m0644 \
      ${orrery}/orrery/layouts/orrery.json \
      ${orrery}/orrery/layouts/orrery.svg \
      "$app/layouts/"
    install -m0644 ${orrery}/orrery/themes/orrery.json "$app/themes/"
    copy_mod ${orrery}/orrery/mods/orrery orrery

    install -m0644 \
      ${t3}/layouts/herdr-t3.json \
      ${t3}/layouts/herdr-t3.svg \
      "$app/layouts/"
    for mod in ${t3}/mods/t3-*; do
      copy_mod "$mod" "$(basename "$mod")"
    done

    install -m0644 ${powertools}/layouts/herdr-powertools.json "$app/layouts/"
    for mod in ${powertools}/packages/*/mods/*; do
      copy_mod "$mod" "$(basename "$mod")"
    done

    install -m0644 \
      ${worldOfCodecraft}/layouts/World-of-Codecraft.json \
      ${worldOfCodecraft}/layouts/World-of-Codecraft.png \
      "$app/layouts/"
    install -m0644 ${worldOfCodecraft}/themes/World-of-Codecraft.json "$app/themes/"
    copy_mod ${worldOfCodecraft}/mods/world-of-codecraft world-of-codecraft

    # Merge each layout's key sections. Activation adds only keys the user has
    # not bound, so this file is a source of new bindings, not a replacement.
    jq -S -s '
      reduce .[] as $doc ({}; reduce ($doc | to_entries[]) as $section (.;
        .[$section.key] = ((.[$section.key] // {}) + $section.value)
      ))
    ' \
      ${kaiju}/mods/kaiju/keys.json \
      ${t3}/keys.json \
      ${powertools}/keys.json \
      ${worldOfCodecraft}/mods/world-of-codecraft/KEYS.json \
      > "$app/keys.json"

    install -m0644 ${lisa}/LICENSE "$licenses/lisa-LICENSE"
    install -m0644 ${lisa}/NOTICE "$licenses/lisa-NOTICE"
    install -m0644 ${kaiju}/LICENSE "$licenses/kaiju-LICENSE"
    install -m0644 ${orrery}/LICENSE "$licenses/orrery-LICENSE"
    install -m0644 ${t3}/LICENSE "$licenses/herdr-t3-LICENSE"
    install -m0644 ${powertools}/LICENSE "$licenses/herdr-powertools-LICENSE"
    install -m0644 ${powertools}/NOTICE "$licenses/herdr-powertools-NOTICE"
    install -m0644 ${worldOfCodecraft}/LICENSE "$licenses/world-of-codecraft-LICENSE"

    runHook postInstall
  '';

  meta = {
    description = "Pinned community layouts, themes, and mods for the Herdr app";
    homepage = "https://herdr.dev/layouts";
    license = with lib.licenses; [
      asl20
      mit
    ];
    platforms = lib.platforms.all;
  };
}
