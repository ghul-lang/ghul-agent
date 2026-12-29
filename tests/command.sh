#!/usr/bin/env bash
# Runs the command with a service that plays back responses.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

agent=$PWD/../command/out/native/ghul-agent
service=$PWD/service/out/native/service
responses=$PWD/responses
directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT

fail() {
    echo "FAILED: $1"
    cat "$directory"/out "$directory"/service 2>/dev/null || true
    exit 1
}

# A new project, and a service with these responses.
start() {
    rm -rf "${directory:?}"/*
    mkdir -p "$directory/project/src" "$directory/project/other"
    printf 'one\ntwo\nthree\n' > "$directory/project/src/a.txt"

    "$service" "$directory" "${@/#/$responses/}" > "$directory/service" &
    service_id=$!

    for _ in $(seq 100); do
        address=$(head -n 1 "$directory/service")
        [ -n "$address" ] && return
        sleep 0.05
    done

    fail "the service didn't start"
}

run() {
    status=0
    timeout 20 "$agent" --project "$directory/project" --write "$directory/project/src" --address "$address" "$@" \
        > "$directory/out" 2>&1 || status=$?
}

has() {
    grep -qF -e "$2" "$directory/$1" || fail "$1 doesn't have: $2"
}

start edit done
GHUL_AGENT_KEY=a-key run "Change it"
[ "$status" = 0 ] || fail "an edit gave $status"
[ "$(cat "$directory/project/src/a.txt")" = $'one\n2\nthree' ] || fail "the file is wrong"
has out "changed src/a.txt"
has out "    2 - two"
has out "    2 + 2"
has out "All [31mdone ūü"
has request-1 "x-api-key: a-key"
has request-1 "anthropic-version: 2023-06-01"
has request-2 '"type":"tool_result","tool_use_id":"t1"'
wait "$service_id"
echo "ok - edits a file"

start create-elsewhere done
run "Create it"
[ ! -e "$directory/project/other/b.txt" ] || fail "it wrote in another directory"
has request-2 '"is_error":true'
wait "$service_id"
echo "ok - doesn't write in another directory"

start refused
GHUL_AGENT_KEY=a-key run "Hello"
[ "$status" = 1 ] || fail "a refusal gave $status"
has out "the model's service refused the request: no such key"
if grep -q "a-key" "$directory/out"; then fail "it shows the key"; fi
wait "$service_id"
echo "ok - shows why the service refused"

run "Hello"
[ "$status" = 1 ] || fail "no service gave $status"
has out "the model can't be reached"
echo "ok - the service isn't there"

start half.open
"$agent" --project "$directory/project" --address "$address" "Hello" > "$directory/out" 2>&1 &
agent_id=$!
for _ in $(seq 100); do grep -q "half a" "$directory/out" && break; sleep 0.05; done
has out "half a"
kill -INT "$agent_id"
status=0
wait "$agent_id" || status=$?
[ "$status" = 1 ] || fail "a stop gave $status"
has out "stopped"
wait "$service_id"
has service "closed"
echo "ok - stops a response"

start break-program repair-program done
cat > "$directory/project/ghul-project.json" <<'END'
{ "name": "program", "kind": "program", "targets": ["native"], "sources": ["src/*.ghul"],
  "dependencies": { "ghul-runtime": { "version": ">=64.7.0" } } }
END
cat > "$directory/project/src/main.ghul" <<'END'
use default

entry(args: string[]) is
    write_line("{args.count} {IO.Std.in.read_line()}")

    try
        write_line(IO.File.read_all_text("../service"))
    catch e: Ghul.UnauthorizedAccessException
        write_line("refused")
    yrt
si
END
# The first build fetches what the project needs.
(cd "$directory/project" && ghul build)
run "Break it, and repair it"
if grep -q "the sandbox isn't supported on this system" "$directory/out"; then
    ./skipped.sh "compiling and running a program"
    if grep -q "The program wrote" "$directory"/request-*; then fail "it ran the program without a sandbox"; fi
    kill "$service_id" 2> /dev/null || true
else
    [ "$status" = 0 ] || fail "a program gave $status"
    has request-2 "The compiler reports 1 error:"
    has request-2 "the program didn't run"
    has request-3 "The compiler doesn't report any errors."
    has request-3 'The program wrote:\n2 typed\nrefused\n'
    [ -z "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'ghul-agent-*' -newer "$directory/project/ghul-project.json")" ] ||
        fail "it left its temporary directory"
    wait "$service_id"
    echo "ok - compiles and runs a program"
fi

status=0
"$agent" --write "$HOME" "Hello" > "$directory/out" 2>&1 || status=$?
[ "$status" = 2 ] || fail "the home directory gave $status"
echo "ok - doesn't write in the whole home directory"
