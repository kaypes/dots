function grubup
    set -f root_cmd
    if not fish_is_root_user
        set -f root_cmd (command -s sudo doas)[1]
        set -q root_cmd[1]
        or return 1
    end

    if test -d /boot/grub2
        set -f cmd $root_cmd grub2-mkconfig -o /boot/grub2/grub.cfg
    else if test -d /boot/grub
        set -f cmd $root_cmd grub-mkconfig -o /boot/grub/grub.cfg
    else
        return 1
    end

    $cmd
end
