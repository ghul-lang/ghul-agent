#!/usr/bin/env bash
# Runs hostile commands in the sandbox, to see that each is denied.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

agent=$(realpath "../command/out/native/ghul-agent")
hostile=$(realpath "hostile/out/native/hostile")
folder=$(mktemp -d)
trap 'rm -rf "$folder"' EXIT
mkdir "$folder/own" "$folder/shown" "$folder/other"
echo secret > "$folder/other/secret"
echo hidden > "$folder/shown/.hidden"
echo open > "$folder/shown/open"
ln -s ../other/secret "$folder/shown/link"

fail() {
    echo "FAILED: $1"
    cat "$folder/out"
    exit 1
}

sandboxed() {
    status=0
    (cd "$folder" && GHUL_AGENT_KEY=a-key timeout 20 "$agent" --sandbox --read=/usr --read=/bin --read=/lib --read=/lib64 \
        --read=/etc/ld.so.cache --write=/dev/null --write="$folder/own" --list="$folder/shown" --read="$folder/shown/open" \
        --environment=PATH=/usr/bin:/bin "$@") > "$folder/out" 2>&1 || status=$?
}

# What it should be able to do.
allowed() {
    sandboxed "${@:2}"
    [ "$status" = 0 ] || fail "$1 gave $status"
    echo "ok - $1"
}

denied() {
    sandboxed "${@:2}"
    [ "$status" != 0 ] || fail "$1 was allowed"
    if grep -q "ghul-agent:" "$folder/out"; then fail "$1 didn't start"; fi
    echo "ok - denies $1"
}

# The agent doesn't run anything on such a system, so there isn't a sandbox to test.
sandboxed -- /bin/true
if grep -q "the sandbox isn't supported on this system" "$folder/out"; then
    ./skipped.sh "the sandbox"
    exit 0
fi

allowed "writes in its own folder" -- /bin/sh -c "echo a > '$folder/own/a' && cat '$folder/own/a' && mv '$folder/own/a' '$folder/own/b' && rm '$folder/own/b'"
allowed "reads what it can read" -- /bin/sh -c "cat '$folder/shown/open' && ls -a '$folder/shown'"
allowed "starts another program" -- /bin/sh -c "ls / > /dev/null || true; true"

denied "a file outside" -- /bin/cat "$folder/other/secret"
denied "a file outside through .." -- /bin/cat "$folder/own/../other/secret"
denied "a file outside through a symbolic link" -- /bin/cat "$folder/shown/link"
denied "a file outside through its own symbolic link" -- /bin/sh -c "ln -s '$folder/other/secret' '$folder/own/link' && cat '$folder/own/link'"
denied "a hard link to a file outside" -- /bin/ln "$folder/other/secret" "$folder/own/name"
denied "a hidden file" -- /bin/cat "$folder/shown/.hidden"
denied "the names in another folder" -- /bin/ls "$folder/other"
denied "a change to a file that it can read" -- /bin/sh -c "echo a > '$folder/shown/open'"
denied "truncating a file that it can read" -- /usr/bin/truncate -s 0 "$folder/shown/open"
denied "a new file outside" -- /usr/bin/touch "$folder/shown/new"
denied "deleting a file outside" -- /bin/rm -f "$folder/other/secret"
denied "moving a file outside" -- /bin/mv "$folder/other/secret" "$folder/own/"
denied "another process's environment" -- /bin/cat "/proc/$$/environ"
denied "a signal to another process" -- /bin/kill -0 $$
denied "a signal to its parent" -- /bin/sh -c 'kill -0 $PPID'
denied "a new process group" --single-process-group -- /usr/bin/setsid --wait /bin/true
denied "a new namespace" -- /usr/bin/unshare --user /bin/true
denied "too much memory" --memory=100000000 --read="$hostile" -- "$hostile" memory 200
allowed "some memory" --memory=100000000 --read="$hostile" -- "$hostile" memory 20

# IPv4, IPv6, a socket on the same computer, and one to the kernel.
for family in 2 10 1 16; do
    "$hostile" socket "$family" > /dev/null || fail "this computer has no sockets of address family $family"
    denied "a socket of address family $family" --read="$hostile" -- "$hostile" socket "$family"
done

sandboxed -- /usr/bin/env
[ "$(cat "$folder/out")" = "PATH=/usr/bin:/bin" ] || fail "the environment has more in it"
echo "ok - has an empty environment"

exec 9< "$folder/other/secret"
denied "an inherited file descriptor" -- /bin/sh -c "cat <&9"
exec 9<&-

[ "$(cat "$folder/other/secret" "$folder/shown/open")" = $'secret\nopen' ] || fail "a file changed"
