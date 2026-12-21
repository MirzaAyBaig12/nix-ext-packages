#!/usr/bin/env bash
# Moves the natsumi pin to the newest vX.Y.Z tag and refreshes fx-autoconfig
# in .tack/pins.lock.json (nixpkgs is left alone).
# DRY_RUN=1 ./scripts/update-natsumi.sh   -> only report what would change
set -euo pipefail
cd "$(dirname "$0")/.."

tag() { jq -r .natsumi.tag .tack/pins.lock.json; }

if [[ -n ${DRY_RUN:-} ]]; then
  tack look fx-autoconfig natsumi
  exit 0
fi

current=$(tag)
tack update --accept fx-autoconfig natsumi
bumped=""
[[ $(tag) != "$current" ]] && bumped=$(tag)
echo "[natsumi] $current -> $(tag)"

if [[ -n ${CI:-} ]]; then
  git add .tack
  if git diff --cached --quiet; then
    echo "[natsumi] nothing to update"
    exit 0
  fi
  if [[ -n $bumped ]]; then
    msg="natsumi: bump to $bumped"
  else
    msg="natsumi: update pins"
  fi
  git -c user.name="github-actions[bot]" \
      -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
      commit -m "$msg"
fi
