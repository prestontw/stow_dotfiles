### MANAGED BY RANCHER DESKTOP START (DO NOT EDIT)
set --export --prepend PATH "/Users/preston/.rd/bin"
### MANAGED BY RANCHER DESKTOP END (DO NOT EDIT)

set -gx EDITOR hx
fish_add_path --path --append /opt/homebrew/bin /opt/homebrew/sbin

if status is-interactive
    mise activate fish | source
    starship init fish | source
    atuin init fish | source
end
