## NixOS Lima config

My NixOS lima config based on <https://github.com/nixos-lima/nixos-lima-config-sample/tree/8d444a2b5f9e44ef0918a39f9a2185e44923f066>.
I want this config to be within my config/dotfiles directory, so I didn't fork their repo.
Inspiration and information also comes from:

- <https://www.joshkasuboski.com/posts/nix-dev-environment/>
- <https://jvns.ca/blog/2023/07/10/lima--a-nice-way-to-run-linux-vms-on-mac/>
- <https://www.metachris.dev/2025/11/sandbox-your-ai-dev-tools-a-practical-guide-for-vms-and-lima/>

### Installation

Install `lima` and `just`.
With `brew`, this would be

```sh
brew install lima just
brew tap slp/krun
brew install krunkit
```

The VM uses Lima's [krunkit](https://lima-vm.io/docs/config/vmtype/krunkit/) VM type so the guest can use the host GPU through Mesa's Venus Vulkan driver (for faster Playwright tests).
After `just apply`, check that the GPU is visible from inside the VM:

```sh
ls /dev/dri               # expect renderD128
vulkaninfo --summary      # expect a "Virtio-GPU Venus" device, not only llvmpipe
```

Headless Chromium needs extra flags to use it; see [GPU-accelerated Chromium](#gpu-accelerated-chromium).

Under krunkit, `writable: false` on a virtiofs mount is not enforced (the guest can remount it writable), so git repos are not mounted.
Push them into the VM over ssh and fetch changes back out:

```sh
limactl shell nix-dev -- jj git init ~/git/<repo>   # once, to create the guest repo
jj git push --remote lima --bookmark main           # host changes into the VM
jj git fetch --remote lima                          # VM changes back to the host
```

You can still enable the VM to see specific directories by replacing `mounts` in `nixos.yaml` with paths on the host and VM, keeping in mind that the guest can write to them.
Example:

```yaml
mounts:
  - location: "~/git/datastar-f-sharp-experiment"
    mountPoint: "/home/{{.User}}.guest/git/datastar-f-sharp-experiment"
    writable: true
  - location: "~/.dotfiles"
    mountPoint: "/home/{{.User}}.guest/.dotfiles"
    writable: false
```

### GPU-accelerated Chromium

`packages.nix` takes Mesa 26.1 from NixOS 26.05 and patches its Venus driver with the files in `mesa/`, so the first `just apply` after a Mesa change builds Mesa from source in the VM.

- `venus-blob-alignment.patch` rounds GPU memory to the host's 16K pages; without it `vulkaninfo` fails with `ERROR_OUT_OF_HOST_MEMORY`.
  Mesa 26.3 rounds blobs itself (commit `4cf0989083d`).
- `venus-force-swapchain.patch` (`VN_FORCE_SWAPCHAIN=1`) advertises `VK_KHR_swapchain`, which ANGLE requires even when rendering offscreen.
  Presenting to a window still does not work.
- `venus-fake-provoking-vertex.patch` (`VN_FAKE_PROVOKING_VERTEX=1`) advertises `VK_EXT_provoking_vertex`, which MoltenVK lacks and without which ANGLE won't offer the GLES 3.0 that Chromium needs.
  Flat-shaded varyings take the first vertex's value instead of the last's.

Mesa stays on 26.1 because krunkit 1.3.2 (libkrun 1.19.8) loses the GPU under Mesa 26.3.
From 26.3, Venus asks the host to signal a fence for each queue submission that has one.
The Venus code in krunkit's virglrenderer fork then signals every pending fence on a queue as soon as the first one completes, before the GPU has finished their work.
ANGLE frees Metal events the GPU is still using, Metal aborts the command buffer, and the device is lost.
The host's GPU thread then waits forever, so Chromium's GPU process hangs in `virtio_gpu_vram_mmap`, and `ps` hangs with it.
Once krunkit fixes this, drop the `nixpkgs-mesa` input; the change that moved to NixOS 26.11 has 26.3 versions of the patches.

Launch Chromium with this environment and these flags, for example in a Playwright config:

```ts
launchOptions: {
  args: [
    '--use-gl=angle',
    '--use-angle=vulkan',
    '--ignore-gpu-blocklist',
    '--disable-angle-features=enableMultisampledRenderToTexture',
  ],
  env: { ...process.env, VN_FORCE_SWAPCHAIN: '1', VN_FAKE_PROVOKING_VERTEX: '1', VN_PERF: 'no_multi_ring' },
},
```

- `--disable-angle-features=enableMultisampledRenderToTexture` keeps krunkit from crashing.
  ANGLE emulates multisampled render-to-texture on this driver (it never does on SwiftShader); on Venus the emulation's images fail to allocate (`Internal Vulkan error (-8)`), ANGLE then builds a pipeline for a subpass the render pass lacks, and MoltenVK reads past its subpass array and takes the VM down.
  Without the feature ANGLE uses plain MSAA renderbuffers, as on SwiftShader.
- `VN_PERF=no_multi_ring` keeps each browser on one decode thread in the host renderer, whose handle lookups don't take the lock that adding handles does. It is a precaution: the crash above happens without it.
- Don't enable Chromium's own Vulkan features (`--enable-features=Vulkan,...`): its GPU process segfaults on Venus.

`chrome://gpu` and the WebGL renderer string should then name `Virtio-GPU Venus (Apple M1 Pro)`.
On wingspan-ui this cut a screenshot from about 745 ms to 217 ms and both browser suites from 71 minutes to 12.
GPU screenshots are identical from run to run but differ from SwiftShader's, so baselines need re-approving after switching.

If the VM stops abruptly, krunkit probably crashed.
Look on the Mac for `~/Library/Logs/DiagnosticReports/krunkit-*.ips`; a faulting thread named `vkr-ring-*` with MoltenVK frames means the GPU path.
To find the API misuse behind such a crash, run the browser under the Khronos validation layer (`nix build nixpkgs#vulkan-validation-layers`, then `VK_ADD_LAYER_PATH=<out>/share/vulkan/explicit_layer.d VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation`), and write its log through `dd oflag=sync`: the guest loses unflushed writes when krunkit dies.

### VM creation

Run

```sh
just create
just shell
```

### Convenient VM and Ghostty integration

As much as I like zellij and tmux, I like [Aerospace](https://github.com/nikitabobko/AeroSpace) more.
I want to open new tabs and windows as actual tabs and windows rather than virtual panes and windows within a multiplexer.
However, the default Ghostty new tab and new window behaviors open on my host machine rather than within the VM.

`just ty` opens up a new Ghostty window configured such that new tabs and windows all start within the VM and within a specified directory if given.
One difference from a native experience: if I move to a sub-directory and hit Command+n, the new window will open in the sub-directory.
In this setup, the new window will open up in the original specified path, not the sub-directory.
(This is good enough to me, and is similar to what the Codex desktop app does when connected to a remote computer.)

### Coding agents and updates

This setup uses a pinned stable nix version.
I tried using unstable nixpkgs to get the latest and greatest coding agents, but it was still behind the most recent releases, regrettably resulting in GPT-6 being available locally on my host machine but not when remoting into this dev box.

To try to get the latest and greatest agent harnesses earlier than nixpkgs, I download and manage them through `mise` (which I also like to use to manage language servers (or other tooling that Nix doesn't exactly have right for me, like when I tried to use [typeshare](https://github.com/1Password/typeshare) in a project and only Go was supported in nix's version)).

Other tools, jj and Starship included, come from nixpkgs (`packages.nix`).

To update tools managed by `mise`, edit either the files on the host and run `just update-mise-tools` or run `mise upgrade` from within the VM.
`just update-mise-tools` (and so `just apply`) also uninstalls tools removed from `guest-mise.toml`.
Note that you will need to edit the appropriate config file if there are version constraints for your tools: `guest-mise.toml` if running from the host; or the VM user's global mise config (normally `~/.config/mise/config.toml`) if already shell'ed into the VM.

### Recovering Codex after VM maintenance

After a restart or tool upgrade, a remote Codex agent may report:

> the command runner failed twice because its `codex-code-mode-host` executable is missing

This is likely due to the host Codex client trying to connect to the VM Codex server that was just deleted.

This shouldn't happen anymore, but if it does, restart the SSH connection to fix.

### Adding and configuring packages

I've tried to arrange this so you really only need to edit `packages.nix`.
There's a simple list to add programs that don't need major integrations (`helix` or `jj`, for example), but there's also space to configure programs that need to integrate with other programs.
For example, my configuration customizes the default shell experience with `fish`, `atuin`, `starship`, etc.
This require some integration points, so we usually `.enable` them instead of adding them to the flat list.

Search the [package list](https://search.nixos.org/packages) and the [options list](https://search.nixos.org/options) for package names and options to configure them if they require more integrations to function properly.

### Dotfiles

`home.nix` uses [Home Manager](https://github.com/nix-community/home-manager) to write my jj, Starship, Helix, and Atuin configs into the VM.
They mirror the Stow packages in `~/.dotfiles` on the host (`jj/`, `starship/`, `helix/`, `atuin/`), which I keep in sync by hand.
Search the [Home Manager options](https://home-manager-options.extranix.com/) to configure more programs.

`just apply` activates `home.nix` along with the system configuration.
To activate only `home.nix`, without restarting the VM, run `just home`.
Inside the VM, `home-manager switch --flake /etc/nixos` activates whatever `just apply` or `just home` last copied there.

If a file that `home.nix` writes already exists, activation stops and names it; move it aside and rerun.

Home Manager writes its jj settings to `~/.config/jj/conf.d/`, so `~/.config/jj/config.toml` stays writable for trying settings with `jj config set --user`.
On a new VM, run `touch ~/.config/jj/config.toml` first: without it, jj tries to write to Home Manager's read-only file instead.

Home Manager runs standalone, as the Lima user, rather than as a NixOS module: the module would need the user declared in NixOS, but Lima creates it at boot.
So `flake.nix` names the user (`preston`, after the host user) for Home Manager.

### Differences from the sample config

- Home Manager shares the NixOS configuration's flake and lock file, and only manages a few configs; on other machines I use `stow`.
- `just` rather than setup shell scripts for provisioning and updates
- Focuses on my user, name, and architecture rather than being more general purpose.
- Only share specific directories (none by default) rather than giving access to all of my computer.
- Packages and their shell integration are together in `packages.nix`.
