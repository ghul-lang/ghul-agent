#!/usr/bin/env bash
# Runs hostile commands with limits, to see that each is refused.
set -euo pipefail

agent=$(realpath "$(dirname "${BASH_SOURCE[0]}")/../command/out/native/ghul-agent")
hostile=$(realpath "$(dirname "${BASH_SOURCE[0]}")/hostile/out/native/hostile")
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

confined() {
    status=0
    (cd "$folder" && GHUL_AGENT_KEY=a-key timeout 20 "$agent" --confined --read=/usr --read=/bin --read=/lib --read=/lib64 \
        --read=/etc/ld.so.cache --write=/dev/null --write="$folder/own" --list="$folder/shown" --read="$folder/shown/open" \
        --variable=PATH=/usr/bin:/bin "$@") > "$folder/out" 2>&1 || status=$?
}

# What it should be able to do.
allowed() {
    confined "${@:2}"
    [ "$status" = 0 ] || fail "$1 gave $status"
    echo "ok - $1"
}

refused() {
    confined "${@:2}"
    [ "$status" != 0 ] || fail "$1 was allowed"
    if grep -q "ghul-agent:" "$folder/out"; then fail "$1 didn't start"; fi
    echo "ok - refuses $1"
}

allowed "writes in its own folder" -- /bin/sh -c "echo a > '$folder/own/a' && cat '$folder/own/a' && mv '$folder/own/a' '$folder/own/b' && rm '$folder/own/b'"
allowed "reads what it can read" -- /bin/sh -c "cat '$folder/shown/open' && ls -a '$folder/shown'"
allowed "starts another program" -- /bin/sh -c "ls / > /dev/null || true; true"

refused "a file outside" -- /bin/cat "$folder/other/secret"
refused "a file outside through .." -- /bin/cat "$folder/own/../other/secret"
refused "a file outside through a link" -- /bin/cat "$folder/shown/link"
refused "a file outside through its own link" -- /bin/sh -c "ln -s '$folder/other/secret' '$folder/own/link' && cat '$folder/own/link'"
refused "a second name for a file outside" -- /bin/ln "$folder/other/secret" "$folder/own/name"
refused "a hidden file" -- /bin/cat "$folder/shown/.hidden"
refused "the names in another folder" -- /bin/ls "$folder/other"
refused "a change to a file that it can read" -- /bin/sh -c "echo a > '$folder/shown/open'"
refused "an empty file in place of one" -- /usr/bin/truncate -s 0 "$folder/shown/open"
refused "a new file outside" -- /usr/bin/touch "$folder/shown/new"
refused "deleting a file outside" -- /bin/rm -f "$folder/other/secret"
refused "moving a file outside" -- /bin/mv "$folder/other/secret" "$folder/own/"
refused "another process's environment" -- /bin/cat "/proc/$$/environ"
refused "a signal to another process" -- /bin/kill -0 $$
refused "a signal to its parent" -- /bin/sh -c 'kill -0 $PPID'
refused "a new group" --one-group -- /usr/bin/setsid --wait /bin/true
refused "a new namespace" -- /usr/bin/unshare --user /bin/true
refused "too much memory" --memory=100000000 --read="$hostile" -- "$hostile" memory 200
allowed "some memory" --memory=100000000 --read="$hostile" -- "$hostile" memory 20

# IPv4, IPv6, a socket on the same computer, and one to the kernel.
for family in 2 10 1 16; do
    "$hostile" socket "$family" > /dev/null || fail "this computer has no sockets of family $family"
    refused "a socket of family $family" --read="$hostile" -- "$hostile" socket "$family"
done

confined -- /usr/bin/env
[ "$(cat "$folder/out")" = "PATH=/usr/bin:/bin" ] || fail "the environment has more in it"
echo "ok - has an empty environment"

exec 9< "$folder/other/secret"
refused "an open file of the agent" -- /bin/sh -c "cat <&9"
exec 9<&-

[ "$(cat "$folder/other/secret" "$folder/shown/open")" = $'secret\nopen' ] || fail "a file changed"
