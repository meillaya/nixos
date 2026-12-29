# Herdr, the terminal multiplexer and desktop client for coding agents.
#
# The TUI is `herdr`; the desktop app is `herdr-desktop`, with `herdr-core`
# providing the `hc` runtime both the app and its mods expect. Herdr loads
# images and hot reloads mods only from real files under ~/.config/herdr-app,
# so activation copies the pinned community layouts there and merges their
# missing key bindings into the user's keys.json. Herdr writes its own shipped
# layouts, mods, and AGENTS.md alongside them.
{ ... }:
let
  module =
    { pkgs, lib, ... }:
    let
      layouts = pkgs.callPackage ../../pkgs/herdr-layouts.nix { };
    in
    {
      home.packages = [
        pkgs.herdr
        pkgs.herdr-core
        pkgs.herdr-desktop
      ];

      home.file = {
        ".config/herdr/config.toml".text = ''
          onboarding = false

          [terminal]
          default_shell = "${pkgs.nushell}/bin/nu"
        '';
      };

      home.activation.installHerdrLayouts =
        lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          app="$HOME/.config/herdr-app"
          src=${layouts}/share/herdr-app
          keys="$app/keys.json"

          $VERBOSE_ECHO "herdr: installing layouts and mods in $app"
          $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p \
            "$app/layouts" "$app/mods" "$app/themes" "$app/fonts" \
            "$app/backgrounds" "$app/lisa-kit"

          # Pixel HQ was a single linked layout before these replacements. Its
          # files and mods are user-visible copies now, so remove them here.
          $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f \
            "$app/layouts/pixel-hq.json" \
            "$app/layouts/pixel-hq.svg" \
            "$app/themes/pixel-hq.json"
          for mod in \
            company-agents company-brand company-changes company-files \
            company-hotkeys company-machine-add company-menu company-music \
            company-new-menu company-pane company-spaces company-status \
            company-switcher company-tabs company-toast company-worktree
          do
            $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -rf "$app/mods/$mod"
          done

          # Copy top-level assets only, leaving Herdr's shipped files and the
          # app's own .state directory in place. Replace old links with files.
          for dir in layouts themes fonts backgrounds lisa-kit; do
            for file in "$src/$dir"/*; do
              [ -e "$file" ] || continue
              name=$(basename "$file")
              dest="$app/$dir/$name"
              if [ -L "$dest" ]; then
                $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$dest"
              fi
              $DRY_RUN_CMD ${pkgs.rsync}/bin/rsync -aL --checksum \
                --no-owner --no-group --chmod=u+rwX,go+rX "$file" "$dest"
            done
          done

          # Each mod is a real directory. Keep Herdr's generated type files and
          # replace everything else so removed packages do not linger.
          for mod in "$src/mods"/*; do
            name=$(basename "$mod")
            dest="$app/mods/$name"
            if [ -L "$dest" ]; then
              $DRY_RUN_CMD ${pkgs.coreutils}/bin/rm -f "$dest"
            fi
            $DRY_RUN_CMD ${pkgs.coreutils}/bin/mkdir -p "$dest"
            $DRY_RUN_CMD ${pkgs.rsync}/bin/rsync -aL --delete --checksum \
              --exclude=gpui-kit.d.ts \
              --exclude=jsconfig.json \
              --no-owner --no-group \
              --chmod=u+rwX,go+rX \
              "$mod/" "$dest/"
          done

          # keys.json belongs to the person. Add missing sections and keys,
          # and leave every existing binding untouched.
          if [ -L "$keys" ]; then
            printf '%s\n' "herdr: $keys is a symlink; left it unchanged" >&2
          elif [ -f "$keys" ]; then
            if [ -z "$DRY_RUN_CMD" ]; then
              tmp=$(${pkgs.coreutils}/bin/mktemp "$app/.keys.json.XXXXXX")
              if ${pkgs.jq}/bin/jq -e 'type == "object"' "$keys" >/dev/null 2>&1 \
                && ${pkgs.jq}/bin/jq -S --slurpfile layout "$src/keys.json" '
                  reduce ($layout[0] | to_entries[]) as $section (.;
                    if ((.[$section.key] // {}) | type) != "object" then
                      error("section is not an object")
                    else
                      .[$section.key] = ($section.value + (.[$section.key] // {}))
                    end
                  )
                ' "$keys" > "$tmp" 2>/dev/null
              then
                if [ "$(${pkgs.jq}/bin/jq -cS . "$keys")" != "$(${pkgs.jq}/bin/jq -cS . "$tmp")" ]; then
                  ${pkgs.coreutils}/bin/chmod --reference="$keys" "$tmp"
                  ${pkgs.coreutils}/bin/mv -f "$tmp" "$keys"
                fi
              else
                printf '%s\n' "herdr: could not merge layout keys into $keys; left it unchanged" >&2
              fi
              ${pkgs.coreutils}/bin/rm -f "$tmp"
            else
              echo "herdr: would merge layout key sections into $keys"
            fi
          elif [ ! -e "$keys" ]; then
            printf '%s\n' "herdr: $keys does not exist yet; open Herdr once, then run home-switch again to merge layout keys" >&2
          else
            printf '%s\n' "herdr: $keys is not a regular file; left it unchanged" >&2
          fi
        '';
    };
in
{
  den.aspects.herdr = {
    provides.to-users.homeManager = module;
    homeManager = module;

    darwin =
      { pkgs, ... }:
      {
        environment.systemPackages = [ pkgs.herdr-desktop ];
      };
  };
}
