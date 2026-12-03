# After editing this file, run `just apply` on the host.
{ pkgs, pkgs-mesa, ... }:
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
    # Ships fish completions, which fish picks up from the system profile.
    jujutsu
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
  # Mesa 26.1 from NixOS 26.05: krunkit loses the GPU under the per-submit
  # fences that Venus uses from Mesa 26.3.
  # Patched so Venus works on 16K-page hosts and Chromium's ANGLE can run on
  # it; see "GPU-accelerated Chromium" in README.md.
  # Mesa builds from source in the VM.
  hardware.graphics.package = pkgs-mesa.mesa.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./mesa/venus-blob-alignment.patch
      ./mesa/venus-force-swapchain.patch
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
    # Atuin reads the config that home.nix writes.
    atuin init fish | source
  '';
  # Installs starship and starts it in interactive shells, except in dumb
  # terminals. It reads ~/.config/starship.toml when that exists.
  programs.starship.enable = true;
  programs.direnv.enable = true;

  # Shims also make the agents available to non-interactive SSH commands.
  environment.extraInit = ''
    export PATH="''${XDG_DATA_HOME:-$HOME/.local/share}/mise/shims:$PATH"
  '';

  # limactl shell forwards TERM with its pseudo-terminal, but not COLORTERM.
  # Declare the VM's true-color support so Helix shows its theme in full color.
  environment.sessionVariables = {
    COLORTERM = "truecolor";
    EDITOR = "hx";
    VISUAL = "hx";
    # Let mise own Claude Code updates, including the selected version.
    DISABLE_AUTOUPDATER = "1";
  };
}
