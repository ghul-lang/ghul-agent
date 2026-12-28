# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program" a bbb cc)" = "bbb: 3" ]
[ "$("$program" ghul)" = "ghul: 4" ]
