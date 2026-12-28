# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program" 5)" = $'1\n2\nFizz\n4\nBuzz' ]
[ "$("$program" 15 | tail -n 2)" = $'14\nFizzBuzz' ]
