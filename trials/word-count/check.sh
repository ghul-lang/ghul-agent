# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$(printf 'the cat and The hat\nand  the bat\n' | "$program")" = $'and: 2\nbat: 1\ncat: 1\nhat: 1\nthe: 3' ]
[ -z "$(printf '' | "$program")" ]
