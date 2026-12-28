set -gx BUN_INSTALL "$HOME/.bun"

# Apply local fish-compatible profile if present
if test -f ~/.fish_profile
    source ~/.fish_profile
end

for nix_profile in \
    /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish \
    $HOME/.nix-profile/etc/profile.d/nix.fish
    if test -r $nix_profile
        source $nix_profile
        break
    end
end
set -e nix_profile

for brew_bin in /home/linuxbrew/.linuxbrew/bin/brew $HOME/.linuxbrew/bin/brew
    if test -x $brew_bin
        $brew_bin shellenv fish | source
        break
    end
end
set -e brew_bin

fish_add_path -g ~/.local/bin ~/.cargo/bin ~/.pixi/bin "$BUN_INSTALL/bin"

fish_add_path -ga ~/.local/share/mise/shims
set -l editor (command -s hx helix)
if set -q editor[1]
    set -gx EDITOR $editor[1]
    set -gx VISUAL $editor[1]
end

# Format man pages
set -gx MANROFFOPT -c
set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
