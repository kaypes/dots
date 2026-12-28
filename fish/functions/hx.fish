function hx --wraps helix
    if command -q hx
        command hx $argv
    else
        helix $argv
    end
end
