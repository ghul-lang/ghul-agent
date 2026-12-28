# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
[ "$("$program")" = $'Ann (30)\nAnn buys lamp for 20\nBob (41)\nBob buys lamp for 20\nthe oldest is Bob' ]
if grep -rq 'PERSON' src; then exit 1; fi
grep -rq 'class CUSTOMER(full_name: string' src
grep -rq 'class PRODUCT(name: string' src
grep -rq 'oldest.full_name' src
