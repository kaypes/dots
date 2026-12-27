#!/bin/sh
set -eu

# Include sbin dirs omitted from non-root PATH on some distros (e.g. Debian)
for p in /usr/local/sbin /usr/sbin /sbin; do
	case ":$PATH:" in
	*":$p:"*)
		;;
	*)
		PATH="$PATH:$p"
		;;
	esac
done
export PATH
unset p

has() {
	command -v "$1" >/dev/null 2>&1
}

if [ "$(id -u)" -eq 0 ]; then
	echo "Error: run as a regular user, not root" >&2
	exit 1
fi

script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
bootstrap_dir="$script_dir/bootstrap"
if [ ! -r "$bootstrap_dir/bootstrap.fish" ]; then
	echo "Error: $bootstrap_dir/bootstrap.fish not found" >&2
	exit 1
fi

if has sudo; then
	root_cmd=sudo
elif has doas; then
	root_cmd=doas
else
	echo "Error: neither sudo nor doas found" >&2
	exit 1
fi

as_root() {
	"$root_cmd" "$@"
}

PMS="
	apk
	apt-get
	dnf
	emerge
	eopkg
	moss
	pacman
	xbps-install
	yum
	zypper
"

pm=
for candidate in $PMS; do
	if has "$candidate"; then
		pm=$candidate
		break
	fi
done
unset candidate

if [ -z "$pm" ]; then
	echo "Error: no supported package manager found" >&2
	exit 1
fi

if [ "$pm" = xbps-install ]; then
	arch=$(xbps-uhelper arch)
else
	arch=$(uname -m)
fi

os_id=
if [ -r /etc/os-release ]; then
	os_id=$(awk -F= '$1 == "ID" { gsub(/"/, "", $2); print $2; exit }' /etc/os-release)
fi

install_rpmfusion() {
	ver=$1
	set --
	if ! rpm -q rpmfusion-free-release >/dev/null 2>&1; then
		set -- "$@" "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${ver}.noarch.rpm"
	fi
	if ! rpm -q rpmfusion-nonfree-release >/dev/null 2>&1; then
		set -- "$@" "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${ver}.noarch.rpm"
	fi
	if [ "$#" -gt 0 ]; then
		as_root dnf install -y "$@"
	fi
}

case "$pm" in
apk)
	install_cmd="apk add"
	as_root apk update
	as_root apk upgrade
	as_root apk add bash build-base ca-certificates coreutils curl findutils fish flatpak fontconfig gcompat git grep gzip icu-data-full icu-libs sed shadow tar tzdata unzip util-linux xz
	;;

apt-get)
	install_cmd="env DEBIAN_FRONTEND=noninteractive apt-get install -y"

	# Enable 32-bit arch for Steam and gaming libraries
	if [ "$arch" = x86_64 ] && ! dpkg --print-foreign-architectures | grep -qx i386; then
		as_root dpkg --add-architecture i386
	fi

	as_root apt-get update --allow-releaseinfo-change
	as_root env DEBIAN_FRONTEND=noninteractive apt-get upgrade -y --with-new-pkgs
	as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y bash build-essential ca-certificates curl fish flatpak fontconfig git unzip xz-utils
	;;

dnf | eopkg | yum)
	install_cmd="$pm install -y"
	curl_pkg=curl

	if [ "$pm" = dnf ]; then
		curl_pkg=/usr/bin/curl
		fedora_ver=$(rpm -E %fedora 2>/dev/null || true)
		case "$fedora_ver" in
		'' | *[!0-9]*)
			el_ver=$(rpm -E %rhel 2>/dev/null || true)
			case "$el_ver" in
			'' | *[!0-9]*)
				;;
			*)
				if ! as_root dnf install -y epel-release; then
					as_root dnf install -y "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${el_ver}.noarch.rpm" || true
				fi
				;;
			esac
			unset el_ver
			;;
		*)
			export FEDORA_VER="$fedora_ver"
			install_rpmfusion "$fedora_ver"
			;;
		esac
		unset fedora_ver
	fi

	as_root "$pm" upgrade -y
	as_root "$pm" install -y bash "$curl_pkg" fish flatpak fontconfig git gzip tar unzip xz
	unset curl_pkg

	if [ "$pm" = eopkg ]; then
		as_root eopkg install -y -c system.devel
	elif ! as_root "$pm" install -y @development-tools @c-development shadow-utils; then
		as_root "$pm" install -y "@Development Tools" gcc gcc-c++ make shadow-utils
	fi
	;;

emerge)
	install_cmd="emerge --noreplace"
	as_root emerge --sync
	as_root emerge --deep --newuse --update @world
	as_root emerge --noreplace bash curl fish flatpak fontconfig git unzip xz-utils
	;;

moss)
	install_cmd="moss package add -y"
	as_root moss sync -u -y
	as_root moss package add -y bash build-essential curl fish flatpak fontconfig git unzip xz
	;;

pacman)
	install_cmd="pacman -S --needed --noconfirm"

	# Enable [multilib] for 32-bit Steam and Vulkan libraries
	if [ "$arch" = x86_64 ] && ! pacman-conf -l | grep -qx multilib; then
		as_root sed -i '/^#\[multilib\]/{N;s/^#//;s/\n#/\n/}' /etc/pacman.conf
		if ! pacman-conf -l | grep -qx multilib; then
			printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | as_root tee -a /etc/pacman.conf >/dev/null
		fi
		if ! pacman-conf -l | grep -qx multilib; then
			echo "Error: failed to enable [multilib] in /etc/pacman.conf" >&2
			exit 1
		fi
	fi

	as_root pacman -Syu --needed --noconfirm base-devel bash curl fish flatpak fontconfig git unzip xz
	;;

xbps-install)
	install_cmd="xbps-install -y"
	as_root xbps-install -Syu xbps

	case "$arch" in
	x86_64)
		as_root xbps-install -y void-repo-multilib void-repo-nonfree void-repo-multilib-nonfree
		;;
	x86_64-musl)
		as_root xbps-install -y void-repo-nonfree
		;;
	esac

	as_root xbps-install -Syu
	as_root xbps-install -y base-devel base-system bash curl fish-shell flatpak fontconfig git unzip xz
	# glibc compatibility layer for prebuilt binaries on musl
	case "$arch" in
	*-musl)
		as_root xbps-install -y gcompat
		;;
	esac
	;;

zypper)
	install_cmd="zypper -n install"
	as_root zypper -n refresh

	if [ "$os_id" = opensuse-tumbleweed ] || [ "$os_id" = opensuse-slowroll ]; then
		as_root zypper -n dup
	else
		as_root zypper -n update
	fi

	# 32-bit compatibility needed for Steam on Leap
	if [ "$os_id" = opensuse-leap ] && [ "$arch" = x86_64 ]; then
		as_root zypper -n install grub2-compat-ia32 || true
	fi

	as_root zypper -n install bash curl fish flatpak fontconfig gcc-c++ git pattern:devel_basis unzip xz
	;;
esac

export PM="$pm" ARCH="$arch" ROOT_CMD="$root_cmd" INSTALL_CMD="$install_cmd"
exec fish "$bootstrap_dir/bootstrap.fish" "$@"
