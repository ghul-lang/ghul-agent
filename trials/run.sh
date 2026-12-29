#!/usr/bin/env bash
# Tries the agent with a model on small tasks, and writes a line for each: whether its check passes, the requests, the tokens and
# the seconds. The arguments go to the agent, such as an address or guides. Set TASKS to try only some.
#
#     trials/run.sh <folder> --address http://localhost:8181 --guide guide.md
#
# The folder gets the projects as the agent left them, and what it wrote.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
agent=$here/../command/out/native/ghul-agent
mkdir -p "$1"
results=$(realpath "$1")
shift

for task in ${TASKS:-$(cd "$here" && ls -d */ | tr -d /)}; do
    folder=$results/$task
    [ ! -e "$folder" ] || { echo "$folder exists already"; exit 2; }
    mkdir -p "$folder/project"
    cp -r "$here/$task/src" "$folder/project/src"
    cp -r "$here/$task/src" "$folder/before"
    cat > "$folder/project/ghul-project.json" <<END
{
    "name": "$task",
    "kind": "program",
    "targets": ["native"],
    "sources": ["src/*.ghul"],
    "dependencies": { "ghul-runtime": { "version": ">=64.7.0" } }
}
END
    # The agent's own builds can't fetch anything.
    (cd "$folder/project" && ghul build) > "$folder/first-build" 2>&1 || true

    timeout 900 "$agent" --project "$folder/project" --write "$folder/project/src" --thinking "$@" "$(cat "$here/$task/prompt")" \
        < /dev/null > "$folder/answer" 2>&1 || echo "(exit status $?)" >> "$folder/answer"

    result=failed
    if (cd "$folder/project" && ghul build) > "$folder/last-build" 2>&1 &&
        (cd "$folder/project" && program=out/native/$task answer=$folder/answer before=$folder/before \
            timeout 60 bash -eu "$here/$task/check.sh") > "$folder/check" 2>&1; then
        result=passed
    fi

    echo "$task: $result. $(grep -E '^[0-9]+ requests' "$folder/answer" | tail -n 1)"
done
