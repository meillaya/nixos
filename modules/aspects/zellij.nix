# Zellij, the terminal multiplexer from zellij.dev. One declarative Home
# Manager configuration applies to every host: Catppuccin Mocha, Nushell as
# the default shell, platform-specific clipboard commands, custom layouts, and
# a keymap that extends the default preset with direct navigation bindings.
{ ... }:
let
  module =
    { pkgs, lib, ... }:
    let
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
      copyCommand =
        if isDarwin then
          "pbcopy"
        else
          "${pkgs.wl-clipboard}/bin/wl-copy";
    in
    {
      programs.zellij = {
        enable = true;
        settings = {
          theme = "catppuccin-mocha";
          default_shell = "${pkgs.nushell}/bin/nu";
          default_layout = "main";
          default_mode = "normal";
          mouse_mode = true;
          pane_frames = true;
          pane_frame_style = "titles";
          scroll_buffer_size = 100000;
          copy_command = copyCommand;
          copy_on_select = true;
          copy_clipboard = "system";
          scrollback_editor = "${pkgs.micro}/bin/micro";
          auto_layout = true;
          session_serialization = true;
          serialize_pane_viewport = true;
          scrollback_lines_to_serialize = 100000;
          styled_underlines = true;
          support_kitty_keyboard_protocol = true;
          support_kitty_graphics_protocol = true;
          show_startup_tips = false;
          show_release_notes = false;
          on_force_close = "detach";
          on_quit = "ask_detach";
          focus_follows_mouse = true;
          advanced_mouse_actions = true;
          mouse_hover_effects = true;
          visual_bell = true;
          ui = {
            pane_frames = {
              rounded_corners = true;
              hide_session_name = false;
              border_style = "single";
              floating_border_style = "double";
              floating_border_rounded_corners = true;
            };
          };
        };
        layouts = {
          main = ''
            layout {
                default_tab_template {
                    pane size=1 borderless=true {
                        plugin location="zellij:tab-bar"
                    }
                    children
                    pane size=1 borderless=true {
                        plugin location="zellij:status-bar"
                    }
                }
                tab name="shell" focus=true {
                    pane
                }
            }
          '';
          dev = ''
            layout {
                default_tab_template {
                    pane size=1 borderless=true {
                        plugin location="zellij:tab-bar"
                    }
                    children
                    pane size=1 borderless=true {
                        plugin location="zellij:status-bar"
                    }
                }
                tab name="code" focus=true {
                    pane split_direction="vertical" {
                        pane size="55%" command="micro"
                        pane size="45%" command="yazi"
                    }
                }
                tab name="git" {
                    pane command="lazygit"
                }
                tab name="shell" {
                    pane
                }
            }
          '';
          monitor = ''
            layout {
                default_tab_template {
                    pane size=1 borderless=true {
                        plugin location="zellij:tab-bar"
                    }
                    children
                    pane size=1 borderless=true {
                        plugin location="zellij:status-bar"
                    }
                }
                tab name="monitor" focus=true {
                    pane split_direction="horizontal" {
                        pane size="50%" command="htop"
                        pane size="50%"
                    }
                }
            }
          '';
        };
        extraConfig = ''
          // Custom keys layered over the default preset.
          keybinds preset="default" primary="Ctrl" secondary="Alt" {
              normal {
                  bind "Alt n" { NewPane; SwitchToMode "Normal"; }
                  bind "Alt t" { NewTab; SwitchToMode "Normal"; }
                  bind "Alt x" { CloseFocus; SwitchToMode "Normal"; }
                  bind "Alt f" { ToggleFloatingPanes; SwitchToMode "Normal"; }
                  bind "Alt h" "Alt Left" { MoveFocusOrTab "Left"; }
                  bind "Alt l" "Alt Right" { MoveFocusOrTab "Right"; }
                  bind "Alt j" "Alt Down" { MoveFocus "Down"; }
                  bind "Alt k" "Alt Up" { MoveFocus "Up"; }
                  bind "Alt v" { NewPane "Right"; SwitchToMode "Normal"; }
                  bind "Alt s" { NewPane "Down"; SwitchToMode "Normal"; }
                  bind "Alt p" { SwitchToMode "Pane"; }
                  bind "Alt i" { SwitchToMode "Tab"; }
                  bind "Alt r" { SwitchToMode "Resize"; }
                  bind "Alt m" { SwitchToMode "Move"; }
                  bind "Alt u" { SwitchToMode "Scroll"; }
                  bind "Alt o" { SwitchToMode "Session"; }
                  bind "Alt g" { SwitchToMode "Locked"; }
                  bind "Alt d" { Detach; }
              }
              locked {
                  bind "Alt g" { SwitchToMode "Normal"; }
              }
              pane {
                  bind "h" "Left" { MoveFocus "Left"; }
                  bind "l" "Right" { MoveFocus "Right"; }
                  bind "j" "Down" { MoveFocus "Down"; }
                  bind "k" "Up" { MoveFocus "Up"; }
                  bind "p" { SwitchFocus; }
                  bind ";" { FocusLastPane; }
                  bind "n" { NewPane; SwitchToMode "Normal"; }
                  bind "a" { NewFloatingPane; SwitchToMode "Normal"; }
                  bind "d" { NewPane "Down"; SwitchToMode "Normal"; }
                  bind "r" { NewPane "Right"; SwitchToMode "Normal"; }
                  bind "x" { CloseFocus; SwitchToMode "Normal"; }
                  bind "f" { ToggleFocusFullscreen; SwitchToMode "Normal"; }
                  bind "z" { TogglePaneFrames; SwitchToMode "Normal"; }
                  bind "w" { ToggleFloatingPanes; SwitchToMode "Normal"; }
                  bind "e" { TogglePaneEmbedOrFloating; SwitchToMode "Normal"; }
                  bind "c" { SwitchToMode "RenamePane"; PaneNameInput 0; }
                  bind "i" { TogglePanePinned; SwitchToMode "Normal"; }
                  bind "u" { MutePane; SwitchToMode "Normal"; }
                  bind "g" { IgnorePaneOutput; SwitchToMode "Normal"; }
                  bind "v" { WatchPane; SwitchToMode "Normal"; }
                  bind "Ctrl p" { SwitchToMode "Normal"; }
              }
              tab {
                  bind "h" "Left" "k" "Up" { GoToPreviousTab; }
                  bind "l" "Right" "j" "Down" { GoToNextTab; }
                  bind "n" { NewTab; SwitchToMode "Normal"; }
                  bind "x" { CloseTab; SwitchToMode "Normal"; }
                  bind "r" { SwitchToMode "RenameTab"; TabNameInput 0; }
                  bind "s" { ToggleActiveSyncTab; SwitchToMode "Normal"; }
                  bind "b" { BreakPane; SwitchToMode "Normal"; }
                  bind "[" { BreakPaneLeft; SwitchToMode "Normal"; }
                  bind "]" { BreakPaneRight; SwitchToMode "Normal"; }
                  bind "1" { GoToTab 1; SwitchToMode "Normal"; }
                  bind "2" { GoToTab 2; SwitchToMode "Normal"; }
                  bind "3" { GoToTab 3; SwitchToMode "Normal"; }
                  bind "4" { GoToTab 4; SwitchToMode "Normal"; }
                  bind "5" { GoToTab 5; SwitchToMode "Normal"; }
                  bind "6" { GoToTab 6; SwitchToMode "Normal"; }
                  bind "7" { GoToTab 7; SwitchToMode "Normal"; }
                  bind "8" { GoToTab 8; SwitchToMode "Normal"; }
                  bind "9" { GoToTab 9; SwitchToMode "Normal"; }
                  bind "Ctrl t" { SwitchToMode "Normal"; }
              }
              resize {
                  bind "h" "Left" { Resize "Increase Left"; }
                  bind "j" "Down" { Resize "Increase Down"; }
                  bind "k" "Up" { Resize "Increase Up"; }
                  bind "l" "Right" { Resize "Increase Right"; }
                  bind "H" { Resize "Decrease Left"; }
                  bind "J" { Resize "Decrease Down"; }
                  bind "K" { Resize "Decrease Up"; }
                  bind "L" { Resize "Decrease Right"; }
                  bind "=" "+" { Resize "Increase"; }
                  bind "-" { Resize "Decrease"; }
                  bind "Ctrl n" { SwitchToMode "Normal"; }
              }
              move {
                  bind "h" "Left" { MovePane "Left"; }
                  bind "j" "Down" { MovePane "Down"; }
                  bind "k" "Up" { MovePane "Up"; }
                  bind "l" "Right" { MovePane "Right"; }
                  bind "n" "Tab" { MovePane; }
                  bind "p" { MovePaneBackwards; }
                  bind "Ctrl h" { SwitchToMode "Normal"; }
              }
              scroll {
                  bind "j" "Down" { ScrollDown; }
                  bind "k" "Up" { ScrollUp; }
                  bind "Ctrl f" "PageDown" "Right" "l" { PageScrollDown; }
                  bind "Ctrl b" "PageUp" "Left" "h" { PageScrollUp; }
                  bind "d" { HalfPageScrollDown; }
                  bind "u" { HalfPageScrollUp; }
                  bind "s" { SwitchToMode "EnterSearch"; SearchInput 0; }
                  bind "e" { EditScrollback; SwitchToMode "Normal"; }
                  bind "Ctrl c" { ScrollToBottom; SwitchToMode "Normal"; }
                  bind "Ctrl s" { SwitchToMode "Normal"; }
              }
              session {
                  bind "d" { Detach; }
                  bind "r" { SwitchToMode "RenameSession"; SessionNameInput 0; }
                  bind "w" {
                      LaunchOrFocusPlugin "session-manager" {
                          floating true
                          move_to_focused_tab true
                      };
                      SwitchToMode "Normal"
                  }
                  bind "c" {
                      LaunchOrFocusPlugin "configuration" {
                          floating true
                          move_to_focused_tab true
                      };
                      SwitchToMode "Normal"
                  }
                  bind "Ctrl o" { SwitchToMode "Normal"; }
              }
          }
        '';
      };
    };
in
{
  den.aspects.zellij = {
    provides.to-users.homeManager = module;
    homeManager = module;
  };
}
