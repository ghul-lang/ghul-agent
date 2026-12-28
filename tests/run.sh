#!/usr/bin/env bash
# Builds the agent and runs all its tests.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

ghul test
(cd ../command && ghul build)
(cd service && ghul build)
(cd hostile && ghul build)
./confined.sh
./command.sh
