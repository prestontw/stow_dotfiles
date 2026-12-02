# After editing this file, run `just apply` on the host.
{ pkgs, ... }:
{
  # Program modules below add their own packages; list other tools here.
  environment.systemPackages = with pkgs; [
    atuin
    difftastic
    ghostty.terminfo
    git
    helix
    hyperfine
    jq
    just
    # mise's bundled aqua registry must know the tools in guest-mise.toml;
    # 2026.5 (NixOS 26.05) lacked antigravity-cli, 2026.10 (26.11) has it.
    mise
    nil
    nixpkgs-fmt
    nodejs_24
    ripgrep
    stow
    # `vulkaninfo --summary` should list a Venus device on krunkit.
    vulkan-tools
    watchexec
    zellij
  ];

  # Mesa, including the Venus Vulkan driver krunkit uses to reach the host GPU
  # and Zink for OpenGL on top of it.
  hardware.graphics.enable = true;
  # Patched so Venus works on 16K-page hosts and Chromium's ANGLE can offer
  # GLES 3.0 on MoltenVK; see "GPU-accelerated Chromium" in README.md.
  # Mesa builds from source in the VM.
  hardware.graphics.package = pkgs.mesa.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./mesa/venus-blob-alignment.patch
      ./mesa/venus-fake-provoking-vertex.patch
    ];
  });

  # Upstream binaries installed by mise use the conventional Linux loader.
  programs.nix-ld.enable = true;

  # Run Nix-built images as the Lima user, without an API service.
  virtualisation.podman.enable = true;
  systemd.sockets.podman.enable = false;
  systemd.user.sockets.podman.enable = false;

  programs.fish.enable = true;
  programs.fish.interactiveShellInit = ''
    mise activate fish | source
    # Keep Atuin reading the user config managed by Stow.
    atuin init fish | source
    # mise installs jj without the shell completions nixpkgs used to provide.
    if command -q jj
      COMPLETE=fish jj | source
    end
    
    if test "$TERM" != dumb; and command -q starship
      starship init fish | source
    end
  '';
  programs.direnv.enable = true;

  # Shims also make the agents available to non-interactive SSH commands.
  environment.extraInit = ''
    export PATH="''${XDG_DATA_HOME:-$HOME/.local/share}/mise/shims:$PATH"
  '';

  # limactl shell forwards TERM with its pseudo-terminal, but not COLORTERM.
  # Declare the VM's true-color support so Helix uses its full default theme.
  environment.sessionVariables = {
    COLORTERM = "truecolor";
    EDITOR = "hx";
    VISUAL = "hx";
    # Let mise own Claude Code updates, including the selected version.
    DISABLE_AUTOUPDATER = "1";
  };
}
