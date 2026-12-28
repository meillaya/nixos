# Memoria local voice dictation (the Hex fork at github:meillaya/memoria).
# The flake pin supplies the Memoria package and its Home Manager module; the
# declarative settings below enable the fork's rules and Linux insertion
# guard on every Linux host. The macOS host is deliberately left out until its
# `.app` bundle is built on the Mac and its nix-darwin module can be used.
{ inputs, ... }:
let
  # The NixOS workstations consume this through their users; the standalone
  # home consumes the direct payload. Both get the same module.
  module =
    { ... }:
    {
      imports = [ inputs.memoria.homeManagerModules.default ];

      programs.hex = {
        enable = true;
        autostart = true;
        model = "parakeet_unified_en";
        installModel = true;

        settings = {
          # niri fires the dictation command on key press only, so use press
          # once to start and press again to stop.
          "shortcut_mode" = "toggle";

          # Deterministic rules from the Memoria fork.
          "dictation_processing.rules.enabled" = true;
          "dictation_processing.rules.commands" = true;
          "dictation_processing.rules.fillers" = true;
          "dictation_processing.rules.trailing_space" = true;
          "dictation_processing.rules.dictionary" = [
            { from = "nix os"; to = "NixOS"; }
          ];
          # Personal phrases are added here; longest matches win.
          "dictation_processing.rules.snippets" = [ ];

          # Start Ollama (or another loopback OpenAI-compatible server) and
          # change this to true to clean dictations with a local model.
          "dictation_processing.llm_cleanup.enabled" = false;
          "dictation_processing.llm_cleanup.endpoint" =
            "http://127.0.0.1:11434/v1/chat/completions";
          "dictation_processing.llm_cleanup.model" = "qwen2.5:3b";

          # Linux insertion policy: copy in terminals when synthetic keys are
          # ignored, and never paste after the focused app changes mid-clip.
          "insertion.enabled" = true;
          "insertion.terminal_copy_only" = true;
          "insertion.focus_guard" = true;
          # Per-app overrides, e.g. { "kitty" = "type"; "Zed" = "paste"; }.
          "insertion.methods" = { };
        };
      };
    };
in
{
  den.aspects.memoria = {
    provides.to-users.homeManager = module;
    homeManager = module;
  };
}
