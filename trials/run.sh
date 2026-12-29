#!/usr/bin/env bash
# Tries the agent with a model on small tasks, and writes a line for each: whether its check passes, the requests, the tokens and
# the seconds. The arguments go to the agent, such as an address or guides. Set TASKS to try only some.
#
#     trials/run.sh <directory> --address http://localhost:8181 --guide guide.md
#
# The directory gets the projects as the agent left them, and what it wrote.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
agent=$here/../command/out/native/ghul-agent
mkdir -p "$1"
results=$(realpath "$1")
shift

for task in ${TASKS:-$(cd "$here" && ls -d */ | tr -d /)}; do
    directory=$results/$task
    [ ! -e "$directory" ] || { echo "$directory exists already"; exit 2; }
    mkdir -p "$directory/project"
    cp -r "$here/$task/src" "$directory/project/src"
    cp -r "$here/$task/src" "$directory/before"
    cat > "$directory/project/ghul-project.json" <<END
{
    "name": "$task",
    "kind": "program",
    "targets": ["native"],
    "sources": ["src/*.ghul"],
    "dependencies": { "ghul-runtime": { "version": ">=64.7.0" } }
}
END
    # The agent's own builds can't fetch anything.
    (cd "$directory/project" && ghul build) > "$directory/first-build" 2>&1 || true

    timeout 900 "$agent" --project "$directory/project" --write "$directory/project/src" --thinking "$@" "$(cat "$here/$task/prompt")" \
        < /dev/null > "$directory/answer" 2>&1 || echo "(exit status $?)" >> "$directory/answer"

    result=failed
    if (cd "$directory/project" && ghul build) > "$directory/last-build" 2>&1 &&
        (cd "$directory/project" && program=out/native/$task answer=$directory/answer before=$directory/before \
            timeout 60 bash -eu "$here/$task/check.sh") > "$directory/check" 2>&1; then
        result=passed
    fi

    echo "$task: $result. $(grep -E '^[0-9]+ requests' "$directory/answer" | tail -n 1)"
done
