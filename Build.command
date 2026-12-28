#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Install Apple Command Line Tools with xcode-select --install, then run Build.command again."
  exit 1
fi
bash Scripts/build.sh
echo "Built build/ProfileDeck.app. Drag it into Applications to install."

