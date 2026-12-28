#!/usr/bin/env bash
# Says that a test was skipped because this system doesn't support the sandbox, and what it has instead.
set -euo pipefail

landlock="Landlock isn't enabled"
if grep -q landlock /sys/kernel/security/lsm 2> /dev/null; then landlock="Landlock is enabled"; fi

message="NOT TESTED: $1. It needs x86-64, and Linux 6.12 or later with Landlock. This is $(uname -m), Linux $(uname -r), and $landlock."
echo "$message"
if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::warning::$message"; fi
