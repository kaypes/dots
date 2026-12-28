function fgrep --wraps='grep -F --color=auto'
    command grep -F --color=auto $argv
end
