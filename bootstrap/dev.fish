set -gx PATH /nix/var/nix/profiles/default/bin $HOME/.nix-profile/bin /home/linuxbrew/.linuxbrew/bin $HOME/.linuxbrew/bin $HOME/.bun/bin $HOME/.pixi/bin $HOME/.cargo/bin $HOME/.local/bin $PATH
set -l failed

if test $PM = pacman
    if not command -q paru && not pkg_install paru
        set -l rc 1
        if set -l paru_dir (mktemp -d)
            git clone https://aur.archlinux.org/paru-bin.git $paru_dir
            and env -C $paru_dir makepkg -si --noconfirm
            set rc $status
            rm -rf -- $paru_dir
        end
        test $rc -eq 0
        or set -a failed paru
    end

    if command -q paru
        set -l paru_conf_dir (test -n "$XDG_CONFIG_HOME" && echo $XDG_CONFIG_HOME || echo $HOME/.config)/paru
        if not test -f $paru_conf_dir/paru.conf
            mkdir -p $paru_conf_dir
            and printf '[options]\nInclude = /etc/paru.conf\n\n[options]\nBottomUp\n' >$paru_conf_dir/paru.conf
        end
    end
end

# usermod rejects shells not listed in /etc/shells
set -l fish_path (status fish-path)
if not test -r /etc/shells || not string match -q -- $fish_path </etc/shells
    echo $fish_path | as_root tee -a /etc/shells >/dev/null
end
and as_root usermod -s $fish_path (id -un)
or set -a failed fish-shell

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
or set -a failed flathub

command -q bun
or pkg_install bun
or run_remote bash https://bun.sh/install
or set -a failed bun

command -q mise
or pkg_install mise
or run_remote sh https://mise.run
or set -a failed mise

command -q pixi
or pkg_install pixi
or PIXI_NO_PATH_UPDATE=1 run_remote sh https://pixi.sh/install.sh
or set -a failed pixi

command -q rustup
or run_remote sh https://sh.rustup.rs -y --no-modify-path
or set -a failed rustup

command -q uv
or pkg_install uv
or UV_NO_MODIFY_PATH=1 run_remote sh https://astral.sh/uv/install.sh
or set -a failed uv

command -q brew
or NONINTERACTIVE=1 run_remote bash https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
or set -a failed brew

function install_tbcli
    command -q tbcli
    and return 0

    set -l tb_arch
    switch $ARCH
        case 'x86_64*'
            set tb_arch x64
        case aarch64 arm64
            set tb_arch aarch64
        case '*'
            return 1
    end

    # JetBrains distributes tbcli keyed by the latest Toolbox App (TBA) build number
    set -l build (curl --proto '=https' --tlsv1.2 -fsSL \
        'https://data.services.jetbrains.com/products/releases?code=TBA&latest=true&type=release' \
        | string match -gr '"build"\s*:\s*"([^"]+)"')
    set -q build[1]
    or return 1

    set -l tmp (mktemp)
    or return 1

    set -l install_dir $HOME/.local/share/tbcli
    set -l rc 1
    if curl --proto '=https' --tlsv1.2 -fsSL -o $tmp \
            "https://download.jetbrains.com/toolbox/agent/tbcli-linux-$tb_arch-$build[1].tar.gz"
        and rm -rf -- $install_dir
        and mkdir -p $install_dir $HOME/.local/bin
        and tar -xzf $tmp -C $install_dir
        for candidate in $install_dir/bin/tbcli $install_dir/*/bin/tbcli
            if test -x $candidate
                ln -sf $candidate $HOME/.local/bin/tbcli
                set rc $status
                break
            end
        end
    end

    rm -f -- $tmp
    return $rc
end

install_tbcli
or set -a failed tbcli

if command -q uv
    uv tool install ruff
    or set -a failed ruff
    uv tool install ty
    or set -a failed ty
end

set -l mise_tools java@corretto-21 github:SuperCuber/dotter
# Check `command -q bat` too: Debian/Ubuntu ships the binary as `batcat`
pkg_install bat
and command -q bat
or set -a mise_tools bat
pkg_install eza
or set -a mise_tools eza
pkg_install helix
or set -a mise_tools helix

if command -q mise
    mise install java@corretto-17
    or set -a failed java@corretto-17
    mise use -g $mise_tools
    or set -a failed mise-tools
end

set -l nix_url https://channels.nixos.org/nix-latest
if not command -q nix-env
    # Multi-user Nix daemon requires systemd; fall back to single-user otherwise
    if test -d /run/systemd/system
        run_remote sh $nix_url/nix-installer install --no-confirm
        or set -a failed nix
    else
        as_root install -d -m 755 -o (id -un) /nix
        and run_remote sh $nix_url/install --no-daemon
        or set -a failed nix
    end
end

for nix_profile in \
    /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish \
    $HOME/.nix-profile/etc/profile.d/nix.fish
    if test -r $nix_profile
        source $nix_profile
        break
    end
end

if command -q nix-channel
    nix-channel --add https://channels.nixos.org/nixpkgs-unstable nixpkgs
    and nix-channel --update
    or set -a failed nix-channel
end

set -l repo_root (realpath (status dirname)/..)
if test -n "$repo_root"
    if not test -f $repo_root/.dotter/local.toml
        echo 'packages = ["default"]' >$repo_root/.dotter/local.toml
    end

    # Back up existing configs before `dotter -f` overwrites them
    set -l backup $HOME/.config-backup-(date +%Y%m%d-%H%M%S)
    set -l backup_ok 1
    if mkdir -p $backup
        for app in fish helix ghostty
            if test -e $HOME/.config/$app
                cp -a $HOME/.config/$app $backup/
                or set backup_ok 0
            end
        end
    else
        set backup_ok 0
    end

    if test $backup_ok -eq 1 && command -q mise
        mise -C $repo_root exec -- dotter -f deploy
        or set -a failed dotter
    else
        set -a failed dotter
    end
else
    set -a failed dotter
end

fish -c 'curl -fsSL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source && fisher update'
and fish -c "tide configure --auto --style=Lean --prompt_colors='16 colors' --show_time='24-hour format' --lean_prompt_height='Two lines' --prompt_connection=Disconnected --prompt_spacing=Sparse --icons='Few icons' --transient=No"
or set -a failed fisher-tide

if set -q failed[1]
    echo "Failed: $failed" >&2
    return 1
end
