#!/usr/bin/env fish

if test -z "$PM" || test -z "$ARCH" || test -z "$ROOT_CMD" || test -z "$INSTALL_CMD"
    echo "Error: run setup.sh instead of bootstrap.fish directly" >&2
    exit 1
end

set -l install_cmd (string split ' ' -- $INSTALL_CMD)

function as_root
    $ROOT_CMD $argv
end

function pkg_install -V install_cmd
    as_root $install_cmd $argv
end

function run_remote
    set -l sha256
    if test "$argv[1]" = --sha256
        set sha256 $argv[2]
        set argv $argv[3..]
    end

    set -l interp $argv[1]
    set -l url $argv[2]
    set -l tmp (mktemp)
    or return 1

    curl --proto '=https' --tlsv1.2 -fsSL -o $tmp $url
    and begin
        test -z "$sha256"
        or printf '%s  %s\n' $sha256 $tmp | sha256sum -c - >/dev/null
    end
    and $interp $tmp $argv[3..]

    set -l rc $status
    rm -f -- $tmp
    return $rc
end

set -l script_dir (status dirname)

set -l rc 0

source $script_dir/dev.fish
or set rc 1

source $script_dir/apps.fish
or set rc 1

exit $rc
