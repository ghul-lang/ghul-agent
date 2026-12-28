# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program" triangle 3 4)" = "a triangle: 6.00" ]
[ "$("$program" triangle 5 5)" = "a triangle: 12.50" ]
[ "$("$program" rectangle 2 3)" = "a rectangle: 6.00" ]
[ "$("$program" circle 1)" = "a circle: 3.14" ]
[ "$("$program" triangle 3)" = "that isn't a shape" ]
