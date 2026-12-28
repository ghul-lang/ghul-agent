# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program" a b c)" = $'c\nb\na' ]
[ -z "$("$program")" ]
grep -qE 'STACK\[T' src/stack.ghul
grep -q 'STACK' src/main.ghul
cat > src/main.ghul <<'END'
use default

let numbers = STACK[int]()

numbers.push(1)
numbers.push(2)
write_line("{numbers.pop()} {numbers.is_empty} {numbers.pop()} {numbers.is_empty}")
END
ghul build
[ "$("$program")" = "2 false 1 true" ]
