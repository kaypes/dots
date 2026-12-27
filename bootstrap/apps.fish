set -l flatpaks org.libreoffice.LibreOffice com.vysp3r.ProtonPlus com.sublimemerge.App
set -l nix_pkgs
set -l failed

switch $PM
    case emerge
        pkg_install firefox-bin
        or set -a flatpaks org.mozilla.firefox
    case zypper
        pkg_install MozillaFirefox
        or set -a flatpaks org.mozilla.firefox
    case '*'
        pkg_install firefox
        or pkg_install firefox-esr
        or set -a flatpaks org.mozilla.firefox
end

pkg_install blender
or set -a flatpaks org.blender.Blender

pkg_install mysql-workbench
or set -a nix_pkgs nixpkgs.mysql-workbench

function install_ghostty
    command -q ghostty
    and return 0
    pkg_install ghostty
    and return 0

    switch $PM
        case apk
            # Ghostty is only packaged in Alpine edge/testing
            test -r /etc/apk/repositories
            and string match -qr '^[^#]*/edge/' </etc/apk/repositories
            and as_root apk add -X https://dl-cdn.alpinelinux.org/alpine/edge/testing ghostty
            and return 0
        case apt-get
            not command -q snap
            and run_remote --sha256 d9358da0e24ec55a40eef7eca4310b3db5cd9408205bef1901e68a3cfff851bc \
                bash https://raw.githubusercontent.com/mkasberg/ghostty-ubuntu/bc5eb25faa219a9d33d369c419b34d6faff4d21b/install.sh
            and return 0
        case dnf
            string match -qr '^[0-9]+$' -- "$FEDORA_VER"
            and pkg_install 'dnf-command(copr)'
            and as_root dnf copr enable -y scottames/ghostty
            and pkg_install ghostty
            and return 0
    end

    command -q snap
    and as_root snap install ghostty --classic
    and return 0

    # Final fallback: build Ghostty from the latest release tag with Zig
    set -l ghostty_vers (git ls-remote --tags --sort=-v:refname https://github.com/ghostty-org/ghostty.git 'v[0-9]*' | string match -gr 'refs/tags/v([0-9]+\.[0-9]+\.[0-9]+)$')
    if not set -q ghostty_vers[1]; or not set -l dir (mktemp -d)
        return 1
    end

    set -l rc 1
    set -l tarball $dir/ghostty.tar.gz
    if curl --proto '=https' --tlsv1.2 -fsSL -o $tarball https://release.files.ghostty.org/$ghostty_vers[1]/ghostty-$ghostty_vers[1].tar.gz
        and tar -xzf $tarball --strip-components=1 -C $dir
        set -l zig_spec zig
        if test -r $dir/build.zig.zon
            set -l zig_ver (string match -gr '\.minimum_zig_version\s*=\s*"([^"]+)"' <$dir/build.zig.zon)
            and set zig_spec zig@$zig_ver
        end

        set -l deps
        switch $PM
            case apk
                set deps gtk4.0-dev libadwaita-dev pkgconf ncurses gettext
            case apt-get
                set deps libgtk-4-dev libadwaita-1-dev pkgconf gettext libxml2-utils
            case dnf yum
                set deps gtk4-devel libadwaita-devel pkgconf gettext
            case zypper
                set deps gtk4-devel libadwaita-devel pkgconf ncurses-devel gettext
            case eopkg
                set deps libgtk-4-devel libadwaita-devel pkgconf gettext
            case xbps-install
                set deps gtk4-devel libadwaita-devel pkg-config gettext
        end
        set -q deps[1]
        and pkg_install $deps

        mise where $zig_spec &>/dev/null
        and set -l had_zig

        mise -C $dir exec $zig_spec -- zig build -p $HOME/.local -Doptimize=ReleaseFast -fno-sys=gtk4-layer-shell
        set rc $status

        # Remove Zig afterwards if we only installed it for this build
        set -q had_zig
        or mise uninstall $zig_spec 2>/dev/null
    end

    rm -rf -- $dir
    return $rc
end

function install_godot
    command -q godot-mono
    and return 0
    pkg_install godot-mono
    and return 0

    # Fallback when not in distro repos: manage Godot Mono via fgvm and register a .desktop launcher
    mise use -g dotnet@10 github:patricktcoakley/fgvm
    and mise exec -- fgvm install --default 4.8-stable-mono
    or return 1

    set -l mise_bin (command -s mise)

    mkdir -p $HOME/.local/bin \
        $HOME/.local/share/icons/hicolor/scalable/apps \
        $HOME/.local/share/applications

    string join \n \
        '#!/bin/sh' \
        "exec \"$mise_bin\" exec -- sh -ec 'bin=\$(fgvm which); exec \"\$bin\" \"\$@\"' _ \"\$@\"" >$HOME/.local/bin/godot-mono
    chmod +x $HOME/.local/bin/godot-mono

    curl -fsSL https://raw.githubusercontent.com/godotengine/godot/4.8-stable/misc/logo/icon.svg \
        -o $HOME/.local/share/icons/hicolor/scalable/apps/godot.svg

    string join \n \
        '[Desktop Entry]' \
        'Name=Godot Engine' \
        'GenericName=Game Engine' \
        'Comment=Multi-platform 2D and 3D game engine (.NET)' \
        "Exec=\"$HOME/.local/bin/godot-mono\" %f" \
        'Icon=godot' \
        'Terminal=false' \
        'Type=Application' \
        'MimeType=application/x-godot-project;' \
        'Categories=Development;IDE;' \
        'StartupWMClass=Godot' >$HOME/.local/share/applications/org.godotengine.Godot.desktop

    update-desktop-database $HOME/.local/share/applications 2>/dev/null
    gtk-update-icon-cache -f -t $HOME/.local/share/icons/hicolor 2>/dev/null
    return 0
end

function install_jetbrains_mono_nf
    command -q fc-list
    and fc-list : family | string match -q 'JetBrainsMono Nerd Font'
    and return 0

    set -l font_dir $HOME/.local/share/fonts/JetBrainsMonoNF
    test -d $font_dir
    and count $font_dir/*.ttf >/dev/null 2>&1
    and return 0

    set -l tmp (mktemp)
    or return 1

    set -l rc 1
    if curl --proto '=https' --tlsv1.2 -fsSL -o $tmp \
            https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz
        and mkdir -p $font_dir
        and tar -xJf $tmp -C $font_dir
        set rc 0
        command -q fc-cache
        and fc-cache -f $font_dir
    end

    rm -f -- $tmp
    return $rc
end

install_ghostty
or set -a failed ghostty

install_godot
or set -a failed godot

install_jetbrains_mono_nf
or set -a failed jetbrains-mono-nf

# Arch x86_64: detect GPUs via PCI class 0x03* (AMD/Intel/NVIDIA) and install 32/64-bit Vulkan drivers
if test $PM = pacman && test $ARCH = x86_64
    set -l vulkan_pkgs
    for gpu in /sys/bus/pci/devices/*
        if not test -r $gpu/class || not test -r $gpu/vendor
            continue
        end

        read -l gpu_class <$gpu/class
        if not string match -q '0x03*' -- $gpu_class
            continue
        end

        read -l gpu_vendor <$gpu/vendor
        switch $gpu_vendor
            case 0x1002
                set -a vulkan_pkgs vulkan-radeon lib32-vulkan-radeon
            case 0x8086
                set -a vulkan_pkgs vulkan-intel lib32-vulkan-intel
            case 0x10de
                # Avoid pulling Nouveau if proprietary nvidia-utils is installed or provided
                if pacman -Qq nvidia-utils &>/dev/null
                    set -a vulkan_pkgs lib32-nvidia-utils
                else if not pacman -T nvidia-utils &>/dev/null
                    set -a vulkan_pkgs vulkan-nouveau lib32-vulkan-nouveau
                end
        end
    end

    if set -q vulkan_pkgs[1]
        pkg_install $vulkan_pkgs
        or set -a failed vulkan
    end
end

if not pkg_install steam && not pkg_install steam-installer
    string match -q 'x86_64*' -- $ARCH
    and set -a flatpaks com.valvesoftware.Steam

    test $PM = zypper
    and command -q selinuxenabled
    and selinuxenabled
    and pkg_install selinux-policy-targeted-gaming
end

flatpak install --user -y flathub $flatpaks
or set -a failed flatpak

command -q paru
and paru -S --needed --noconfirm --skipreview aseprite
or set -a nix_pkgs nixpkgs.aseprite

if set -q nix_pkgs[1]
    env NIXPKGS_ALLOW_UNFREE=1 nix-env -iA $nix_pkgs
    or set -a failed nix
end

if set -q failed[1]
    echo "Failed: $failed" >&2
    return 1
end
