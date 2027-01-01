#!/usr/bin/env bash
# Runs the command with a service that plays back responses.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

agent=$PWD/../command/out/native/ghul-agent
service=$PWD/service/out/native/service
responses=$PWD/responses
directory=$(mktemp -d)
service_id=
trap 'rm -rf "$directory"; [ -z "$service_id" ] || kill "$service_id" 2> /dev/null || true' EXIT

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
    timeout 90 "$agent" --project "$directory/project" --write "$directory/project/src" --address "$address" "$@" \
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

start busy done
run "Hello"
[ "$status" = 0 ] || fail "a busy service gave $status"
has out "The model's service is busy. Trying again in 1 second"
has request-2 '"text":"Hello"'
wait "$service_id"
echo "ok - tries again if the service is busy"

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
has out "output (without the stopped response)"
wait "$service_id"
has service "closed"
echo "ok - stops a response"

start break-program repair-program done
cat > "$directory/project/ghul-project.json" <<'END'
{ "name": "program", "kind": "program", "targets": ["native"], "sources": ["src/*.ghul"],
  "dependencies": { "ghul-runtime": { "version": ">=65.0.0" } } }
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

start evaluate-code evaluate-again done
mkdir "$directory/project/library"
cat > "$directory/project/library/ghul-project.json" <<'END'
{ "name": "shapes", "kind": "library", "targets": ["native"], "sources": ["*.ghul"],
  "dependencies": { "ghul-runtime": { "version": ">=65.0.0" } } }
END
printf 'namespace Shapes is\n    square(n: int) -> int => n * n\nsi\n' > "$directory/project/library/shapes.ghul"
cat > "$directory/project/ghul-project.json" <<'END'
{ "name": "program", "kind": "program", "targets": ["native"], "sources": ["src/*.ghul"],
  "post-build": [["touch", "ran-post-build"]],
  "dependencies": { "ghul-runtime": { "version": ">=65.0.0" }, "shapes": { "path": "library" } } }
END
cat > "$directory/project/src/main.ghul" <<'END'
use default

write_line("the program ran")
END
# A picture of one pixel.
png=$(base64 -d <<< iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC | od -An -v -tu1 -w200 | sed 's/^ *//; s/  */ub /g; s/$/ub/')
cat > "$directory/project/src/dot.ghul" <<END
use default

class DOT: Ghul.Renderable is
    init() is si

    representations() -> Collections.Iterable[(mime: string, content: ARRAY[ubyte])] pure =>
        [(mime = "image/png", content = [${png// /, }] |> ARRAY())]
si

@extern("libc", "symlink")
link(target: string, path: string) -> int
END
(cd "$directory/project" && ghul build && rm ran-post-build)
run --images "Try it"
if grep -q "the sandbox isn't supported on this system" "$directory/out"; then
    ./skipped.sh "evaluating code"
    kill "$service_id" 2> /dev/null || true
else
    [ "$status" = 0 ] || fail "evaluating gave $status"
    has request-2 'The code wrote:\nhello\nThe value is:\n[9, 2]'
    has request-2 "code:3,1: error: symbol not found: 'nothing'"
    has request-2 'The value is a picture, 1 × 1 pixels.'
    has request-2 '"type":"image","source":{"type":"base64","media_type":"image/png","data":"iVBORw0KGgo'
    has out "a picture, 1 × 1 pixels"
    has request-3 "refused"
    has request-3 'An earlier call had `add`, `square`, but nothing is kept between calls.'
    has request-3 "/etc/passwd is outside"
    if grep -q "top-level statements will not run" "$directory"/request-*; then fail "it shows a warning about the project's program"; fi
    if grep -q "the program ran" "$directory"/request-*; then fail "it ran the project's program"; fi
    [ ! -e "$directory/project/ran-post-build" ] || fail "it ran the project's commands"
    wait "$service_id"
    echo "ok - evaluates code"

    start run-tests done
    mkdir "$directory/project/tests"
    cat > "$directory/project/ghul-project.json" <<'END'
{ "name": "program", "kind": "program", "targets": ["native"], "sources": ["src/*.ghul"],
  "dependencies": { "ghul-runtime": { "version": ">=65.0.0" } },
  "test": { "sources": ["tests/*.ghul"],
    "dependencies": { "ghul-testing": { "git": "https://github.com/ghul-lang/ghul-testing", "version": ">=0.7.0" } } } }
END
    cat > "$directory/project/src/main.ghul" <<'END'
use default

entry() is
    write_line("the program ran")
si

double(n: int) -> int => n * 2
END
    cat > "$directory/project/tests/double_tests.ghul" <<'END'
use default

@test()
doubles() is
    assert double(2) == 4
si

@test()
is_wrong() is
    assert double(2) == 5
si

@test()
is_in_the_sandbox() is
    let is_refused mut = false

    try
        IO.File.read_all_text("../service")
    catch e: Ghul.UnauthorizedAccessException
        is_refused = true
    yrt

    assert is_refused
si
END
    # This fetches ghul-testing. A test fails, as it should.
    (cd "$directory/project" && ghul test > /dev/null 2>&1) || true
    run "Test it"
    [ "$status" = 0 ] || fail "testing gave $status"
    has request-2 "is_wrong failed"
    has request-2 "2 passed, 1 failed"
    has request-2 "Their exit status is 1."
    if grep -q "the program ran" "$directory/request-2"; then fail "it ran the project's program"; fi
    wait "$service_id"
    echo "ok - runs the project's tests"

    # An error in the project's own code has the path that the model knows.
    # The project's program writes its input in capital letters, and its exit status is the number of its arguments.
    start evaluate-changes done
    cat > "$directory/project/ghul-project.json" <<'END'
{ "name": "program", "kind": "program", "targets": ["native"], "sources": ["src/*.ghul"],
  "dependencies": { "ghul-runtime": { "version": ">=65.0.0" } } }
END
    cat > "$directory/project/src/main.ghul" <<'END'
use default

entry(args: string[]) -> int is
    write_line((IO.Std.read_line() ?? "").to_upper())
    args.count
si
END
    (cd "$directory/project" && ghul build)
    run "Try it"
    [ "$status" = 0 ] || fail "changing files with code gave $status"
    has request-2 '[(\"a b\", \"A B\\n\", 0), (\"c\", \"C\\n\", 0)]'
    has request-2 'These changes were made in the project:\nchanged src/a.txt\nnew file src/new.txt'
    has request-2 "So the program got the text src/main.ghul, and that file didn't run."
    has request-2 "The project stays as it was, because the code didn't end as it should."
    has request-2 "you didn't make src/a.txt, so you can't delete or rename it"
    has request-2 "None of the code's changes were made in the project: "
    has request-2 "readme.txt is outside the folders that you can write in"
    has out "    1 + ONE"
    [ "$(cat "$directory/project/src/a.txt")" = ONE ] || fail "the changed file is wrong"
    [ "$(cat "$directory/project/src/new.txt")" = made ] || fail "the new file is wrong"
    [ ! -e "$directory/project/readme.txt" ] || fail "it wrote in a folder that it can't write in"
    wait "$service_id"
    echo "ok - code runs the program and changes files"

    start evaluate-code done
    cat > "$directory/project/ghul-project.json" <<'END'
{ "name": "program", "kind": "program", "targets": ["native"], "sources": ["src/*.ghul"],
  "dependencies": { "ghul-runtime": { "version": ">=65.0.0" } } }
END
    printf 'broken() -> int => missing\n' > "$directory/project/src/broken.ghul"
    run "Try it"
    has request-2 "src/broken.ghul: 1,"
    if grep -q '\.\.[a-z/]*src/broken' "$directory/request-2"; then fail "the path of an error is wrong"; fi
    wait "$service_id"
    echo "ok - shows where the project's own error is"

    # A program that is stopped still gives what it wrote until then.
    start evaluate-long done
    mkfifo "$directory/typed"
    "$agent" --project "$directory/project" --address "$address" < "$directory/typed" > "$directory/out" 2>&1 &
    agent_id=$!
    exec 7> "$directory/typed"
    echo "Try it" >&7
    started() { compgen -G "${TMPDIR:-/tmp}/ghul-agent-*/started" > /dev/null; }
    for _ in $(seq 400); do started && break; sleep 0.05; done
    started || fail "the code didn't start"
    kill -INT "$agent_id"
    for _ in $(seq 100); do grep -q "stopped" "$directory/out" && break; sleep 0.05; done
    has out "stopped"
    echo "Go on" >&7
    exec 7>&-
    wait "$agent_id" || true
    has request-2 'the user stopped this while it was running\nThe code wrote:\nbefore'
    if grep -q "Its exit status is" "$directory/request-2"; then fail "it gives the exit status of a program that was stopped"; fi
    wait "$service_id"
    echo "ok - stops a program"
fi

status=0
"$agent" --write "$HOME" "Hello" > "$directory/out" 2>&1 || status=$?
[ "$status" = 2 ] || fail "the home directory gave $status"
echo "ok - doesn't write in the whole home directory"
