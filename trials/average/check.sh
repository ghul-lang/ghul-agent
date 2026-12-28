# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program")" = "no numbers" ]
[ "$("$program" 1 2)" = "1.5" ]
[ "$("$program" 2 4 6)" = "4" ]
[ "$("$program" -3)" = "-3" ]
