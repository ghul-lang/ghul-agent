#!/usr/bin/env bash
# Runs hostile commands in the sandbox, to see that each is denied.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

agent=$(realpath "../command/out/native/ghul-agent")
hostile=$(realpath "hostile/out/native/hostile")
directory=$(mktemp -d)
trap 'rm -rf "$directory"' EXIT
mkdir "$directory/own" "$directory/shown" "$directory/other"
echo secret > "$directory/other/secret"
echo hidden > "$directory/shown/.hidden"
echo open > "$directory/shown/open"
ln -s ../other/secret "$directory/shown/link"

fail() {
    echo "FAILED: $1"
    cat "$directory/out"
    exit 1
}

sandboxed() {
    status=0
    (cd "$directory" && GHUL_AGENT_KEY=a-key timeout 20 "$agent" --sandbox --read=/usr --read=/bin --read=/lib --read=/lib64 \
        --read=/etc/ld.so.cache --write=/dev/null --write="$directory/own" --list="$directory/shown" --read="$directory/shown/open" \
        --environment=PATH=/usr/bin:/bin "$@") > "$directory/out" 2>&1 || status=$?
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
    if grep -q "ghul-agent:" "$directory/out"; then fail "$1 didn't start"; fi
    echo "ok - denies $1"
}

# The agent doesn't run anything on such a system, so there isn't a sandbox to test.
sandboxed -- /bin/true
if grep -q "the sandbox isn't supported on this system" "$directory/out"; then
    ./skipped.sh "the sandbox"
    exit 0
fi

allowed "writes in its own directory" -- /bin/sh -c "echo a > '$directory/own/a' && cat '$directory/own/a' && mv '$directory/own/a' '$directory/own/b' && rm '$directory/own/b'"
allowed "reads what it can read" -- /bin/sh -c "cat '$directory/shown/open' && ls -a '$directory/shown'"
allowed "reads its own memory map" --read=/proc/self/maps -- /bin/cat /proc/self/maps
allowed "starts another program" -- /bin/sh -c "ls / > /dev/null || true; true"

denied "the memory map of another process" --read=/proc/self/maps -- /bin/cat /proc/$$/maps
denied "a file outside" -- /bin/cat "$directory/other/secret"
denied "a file outside through .." -- /bin/cat "$directory/own/../other/secret"
denied "a file outside through a symbolic link" -- /bin/cat "$directory/shown/link"
denied "a file outside through its own symbolic link" -- /bin/sh -c "ln -s '$directory/other/secret' '$directory/own/link' && cat '$directory/own/link'"
denied "a hard link to a file outside" -- /bin/ln "$directory/other/secret" "$directory/own/name"
denied "a hidden file" -- /bin/cat "$directory/shown/.hidden"
denied "the names in another directory" -- /bin/ls "$directory/other"
denied "a change to a file that it can read" -- /bin/sh -c "echo a > '$directory/shown/open'"
denied "truncating a file that it can read" -- /usr/bin/truncate -s 0 "$directory/shown/open"
denied "a new file outside" -- /usr/bin/touch "$directory/shown/new"
denied "deleting a file outside" -- /bin/rm -f "$directory/other/secret"
denied "moving a file outside" -- /bin/mv "$directory/other/secret" "$directory/own/"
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
[ "$(cat "$directory/out")" = "PATH=/usr/bin:/bin" ] || fail "the environment has more in it"
echo "ok - has an empty environment"

exec 9< "$directory/other/secret"
denied "an inherited file descriptor" -- /bin/sh -c "cat <&9"
exec 9<&-

[ "$(cat "$directory/other/secret" "$directory/shown/open")" = $'secret\nopen' ] || fail "a file changed"
