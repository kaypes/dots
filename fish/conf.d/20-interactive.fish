status is-interactive
or return

if not set -q _catppuccin_mocha_saved
    if echo y | fish_config theme save catppuccin-mocha --color-theme=dark &>/dev/null
        or echo y | fish_config theme save catppuccin-mocha &>/dev/null
        set -U _catppuccin_mocha_saved 1
    end
end

# Settings for https://github.com/franciscolourenco/done
set -gx __done_min_cmd_duration 10000
set -gx __done_notification_urgency_level low

# Tool activations
if command -q mise
    mise activate fish | source
end

# Abbreviations
abbr -a tarnow 'tar -acf'
abbr -a untar 'tar -xvf'
abbr -a psmem 'ps auxf | sort -nr -k 4'
abbr -a psmem10 'ps auxf | sort -nr -k 4 | head -10'
abbr -a hw 'hwinfo --short'
abbr -a jctl 'journalctl -p 3 -xb'
abbr -a c clear
