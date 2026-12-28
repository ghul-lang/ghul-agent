# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program" 12 18)" = "6" ]
[ "$("$program" --lcm 4 6)" = "12" ]
[ "$("$program" --lcm 21 6)" = "42" ]
for wrong in "5" "--lcm 5" "" "a b" "1 2 3"; do
    status=0
    output=$("$program" $wrong) || status=$?
    [ "$status" = 2 ]
    [ "$output" = "usage: gcd [--lcm] <a> <b>" ]
done
