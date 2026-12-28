function egrep --wraps='grep -E --color=auto'
    command grep -E --color=auto $argv
end
