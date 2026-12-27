# Shared declarative Zen Browser configuration: managed profile "meillaya"
# pointing at ~/.config/zen/8lze40dp.Default Profile (the original browser data).
#
# This reproduces the REAL spaces, pinned tabs, and settings across machines via
# the mei user aspect -> inputs.zen-browser.homeModules.beta. It does NOT copy
# open/non-pinned tabs (per-plan guardrail: spaces+pins declarative sync only).
#
# Space ids are derived from the attribute names (stableId "space:<name>"),
# so rename a space only when its id should change: the zen-browser id ledger
# moves the browser's existing state to the new id on the next switch.
# Pin identity is the live zenSyncId (timestamp form), matching each real pinned tab.
{ config, pkgs, lib, ... }:

let
  zen = config.programs.zen-browser;
in
{
  programs.zen-browser = {
    enable = true;

    # Privacy baseline (matches the plan’s minimal policy set).
    policies = {
      DisableTelemetry = true;
      DisableFirefoxStudies = true;
      EnableTrackingProtection = { Value = true; Locked = true; Cryptomining = true; Fingerprinting = true; };
    };

    profiles.meillaya = {
      # Use the folder containing the actual browser data from the old profile.
      path = "8lze40dp.Default Profile";
      isDefault = true;

      # Live settings (from prefs.js).
      settings = {
        "browser.newtabpage.activity-stream.showSearch" = false;
        # Manning and other sites use a transparent body background. With
        # transparent browser windows on, that shows the dark window behind
        # the page while the site keeps its dark text.
        "browser.tabs.allow_transparent_browser" = false;
        "browser.urlbar.placeholderName" = "DuckDuckGo";
        "zen.view.compact.enable-at-startup" = true;
        "zen.welcome-screen.seen" = true;
      };

      # The profile had stale theme imports in these files. Keep them managed
      # so an old Zen or Sine theme cannot inject page CSS again.
      userChrome = ''
        /* Managed by Nix. Zen and Sine own their stylesheets. */
      '';
      userContent = ''
        /* Managed by Nix. Zen and Sine own their stylesheets. */
      '';

      # Real spaces (spacesForce reproduces exactly these workspaces everywhere).
      spacesForce = true;
      spaces = {
        "Personal" = {
          icon = "chrome://browser/skin/zen-icons/selectable/water.svg";
        };
        "Dev" = {
          icon = "chrome://browser/skin/zen-icons/selectable/code.svg";
        };
        "Work" = {
          icon = "chrome://browser/skin/zen-icons/selectable/briefcase.svg";
        };
      };
    } // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
      # Sine (github.com/CosmoCreeper/Sine) is the mod manager. It injects a
      # bootloader into the application directory, which the signed macOS app
      # cannot take, so only Linux profiles enable it.
      sine.enable = true;
    };
  };

  # Tidy Tabs was removed from the declarative profile. Drop its entry and
  # directory from existing profiles so Sine does not load a missing mod.
  home.activation = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    zenRemoveTidyTabs = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      mods_file=${lib.escapeShellArg "${zen.profilesPath}/${zen.profiles.meillaya.path}/chrome/sine-mods/mods.json"}
      mod_dir=${lib.escapeShellArg "${zen.profilesPath}/${zen.profiles.meillaya.path}/chrome/sine-mods/ai-tabgroups-zenbrowser"}
      if [ -s "$mods_file" ] && ${pkgs.jq}/bin/jq -e 'type == "object"' "$mods_file" >/dev/null 2>&1; then
        ${pkgs.jq}/bin/jq 'del(.["ai-tabgroups-zenbrowser"])' "$mods_file" > "$mods_file.tmp"
        ${pkgs.coreutils}/bin/mv "$mods_file.tmp" "$mods_file"
      fi
      ${pkgs.coreutils}/bin/rm -rf "$mod_dir"
    '';
  };
}
