# Runs in the project, with the program as $program, what the agent wrote as $answer, and the files from before in $before.
grep -q 114 "$answer"
grep -q reduc "$answer"
diff -r "$before" src
