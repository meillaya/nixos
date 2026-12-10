# AI Tab Groups (Tidy Tabs) as a local Sine mod.
#
# The repository is not published in the Sine store, so `sine.mods` cannot
# fetch it. This module installs the pinned repository under chrome/sine-mods
# and merges the mods.json entry that Sine reads on startup. Sine only loads a
# mod's .uc.js when the entry is enabled and marked as a store origin, hence
# `origin = "store"` and `"no-updates" = true`.
#
# Upstream marks the mod broken after Zen removed native tab groups. It is
# pinned to its last commit and installed enabled.
#
# Sine itself is enabled from zen.nix and is Linux only.
{ config, pkgs, lib, ... }:

let
  modId = "ai-tabgroups-zenbrowser";
  zen = config.programs.zen-browser;

  # Last commit on main, 2025-11-08. The repository carries no release tags.
  aiTabGroups = pkgs.fetchFromGitHub {
    owner = "Darsh-A";
    repo = "Ai-TabGroups-ZenBrowser";
    rev = "ca48a8e766b93da0f872d847a36cd1b9f4726496";
    hash = "sha256-y+N6j89TzUTuZW8nAksVeIB4tmP451QzCKAgJJUtDd0=";
  };

  # Fields Sine reads from mods.json. The upstream theme.json points at its
  # remote preferences file; the local copy is installed next to the mod.
  entry = {
    id = modId;
    name = "Tidy Tabs";
    description = "Sorts temporary tabs into tab groups with an AI model, inspired by Arc Max Tidy.";
    homepage = "https://github.com/Darsh-A/Ai-TabGroups-ZenBrowser";
    author = "Darsh A";
    version = "5.1.0";
    enabled = true;
    "no-updates" = true;
    origin = "store";
    preferences = "preferences.json";
    style = {
      chrome = "";
      content = "";
    };
    scripts = {
      "tab_sort_clear.uc.js" = {
        include = [ "chrome://browser/content/browser.xhtml" ];
      };
    };
  };

  entryFile = pkgs.writeText "${modId}-mods-entry.json" (builtins.toJSON entry);
  modsDir = "${zen.profilesPath}/${zen.profiles.meillaya.path}/chrome/sine-mods";
in
{
  home.file = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    "${modsDir}/${modId}" = {
      source = aiTabGroups;
      recursive = true;
    };
  };

  # Sine writes mods.json when a mod is toggled, so the file is a plain file
  # under the profile and not a store symlink.
  home.activation = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    zenAiTabGroups = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      mods_file=${lib.escapeShellArg "${modsDir}/mods.json"}
      mkdir -p "$(dirname "$mods_file")"
      if [[ ! -s "$mods_file" ]]; then
        printf '{}\n' > "$mods_file"
      fi
      ${pkgs.jq}/bin/jq --slurpfile entry ${lib.escapeShellArg "${entryFile}"} \
        '(if type == "object" then . else {} end) | .["${modId}"] = $entry[0]' \
        "$mods_file" > "$mods_file.tmp"
      mv "$mods_file.tmp" "$mods_file"
    '';
  };
}
