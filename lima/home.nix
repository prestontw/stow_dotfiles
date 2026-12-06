# The Lima user's config files. Run `just home` on the host to activate edits
# without restarting the VM; `just apply` activates them too.
# These mirror the Stow packages on the host (jj/, starship/, helix/, atuin/),
# which are kept in sync by hand.
{ pkgs, ... }:
let
  toml = pkgs.formats.toml { };
in
{
  # The Home Manager release this configuration was first activated with.
  # Leave it when upgrading; Home Manager uses it to keep old defaults.
  home.stateVersion = "26.11";

  # Puts `home-manager` on PATH, e.g. for `home-manager switch --flake /etc/nixos`.
  programs.home-manager.enable = true;

  services.rex.enable = true;

  # packages.nix installs jj, starship, and atuin system-wide, so write only
  # their config files rather than use Home Manager's modules for them.

  # jj also reads conf.d/, which keeps ~/.config/jj/config.toml writable for
  # `jj config set --user`.
  xdg.configFile."jj/conf.d/home-manager.toml".source = toml.generate "jj-config.toml" {
    user = {
      email = "preston_tunnell_wilson@brown.edu";
      name = "Preston TW";
    };
    ui = {
      default-command = "log";
      diff-formatter = [
        "difft"
        "--width=$width"
        "--color=always"
        "$left"
        "$right"
      ];
    };
    # `jj bookmark advance` (`jj b a`) moves bookmarks to the closest pushable change.
    revset-aliases."closest_pushable(to)" =
      ''heads(ancestors(to) & mutable() & ~description(exact:"") & (~empty() | merges()))'';
    revsets.bookmark-advance-to = "closest_pushable(@)";
    template-aliases = {
      "format_short_signature(signature)" = "coalesce(signature.email().local(), email_placeholder)";
      # From https://github.com/mitchellh/nixos-config/blob/a5b54e2efcddaab840afc9063e40ebdb83d385fa/users/mitchellh/jujutsu.toml#L25
      "format_timestamp(timestamp)" = "timestamp.ago()";
    };
  };

  # packages.nix starts starship in fish.
  xdg.configFile."starship.toml".source = toml.generate "starship.toml" {
    # Starship leaves the Jujutsu modules out of $all, so place them by the directory.
    format = "$username$hostname$directory$jj_bookmark$jj_change$jj_status$all";
    # jj keeps Git's HEAD detached, so only Git repos show a branch.
    git_branch.only_attached = true;
    git_commit.disabled = true;
    # In jj repos this repeats jj_status.
    git_status.disabled = true;
  };

  # packages.nix starts atuin in fish.
  xdg.configFile."atuin/config.toml".source = toml.generate "atuin-config.toml" {
    # The up arrow searches this shell's history; Ctrl-R still searches all of it.
    filter_mode_shell_up_key_binding = "session";
    # Atuin sets these two in the config it generates on first run, which this
    # file replaces.
    # Enter runs the selected command; Tab puts it on the command line to edit.
    enter_accept = true;
    sync.records = true;
  };

  # Also installs helix, the same build packages.nix lists. Running editors
  # reload their config when it changes.
  programs.helix = {
    enable = true;
    settings = {
      theme = "varua";
      editor = {
        line-number = "relative";
        bufferline = "multiple";
        soft-wrap.enable = true;
        lsp.display-inlay-hints = true;
        file-picker.hidden = false;
      };
      keys.insert.j.k = "normal_mode"; # `jk` leaves insert mode
      keys.normal = {
        ";" = "command_mode";
        ":" = "collapse_selection";
        esc = [
          "collapse_selection"
          "keep_primary_selection"
        ];
        # `j`/`k` move by line so counts match relative line numbers;
        # `gj`/`gk` move by wrapped line, as in Vim.
        j = "move_line_down";
        k = "move_line_up";
        g = {
          k = "move_visual_line_up";
          j = "move_visual_line_down";
        };
      };
    };
    languages.language = [
      {
        name = "nix";
        formatter.command = "nixpkgs-fmt";
      }
    ];
  };
}
