#!/usr/bin/env bash
# Bumps the pinned upstream rev/hash for packages/lsm-installer.nix to the
# latest commit on main of Long0823-1/Linux-Subsystem-for-macOS.
set -euo pipefail
cd "$(dirname "$0")/.."

file=packages/lsm-installer.nix
owner=Long0823-1
repo=Linux-Subsystem-for-macOS
branch=main

cur_rev=$(grep -oP 'rev = "\K[0-9a-f]+' "$file" | head -1)
cur_version=$(grep -oP 'version = "\K[^"]+' "$file" | head -1)

new_rev=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} \
  "https://api.github.com/repos/$owner/$repo/commits/$branch" | jq -r .sha)

if [[ -z $new_rev || $new_rev == "null" ]]; then
  echo "[lsm-installer] couldn't resolve latest commit, skipping"
  exit 0
fi
if [[ $new_rev == "$cur_rev" ]]; then
  echo "[lsm-installer] up to date ($cur_rev)"
  exit 0
fi

commit_date=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} \
  "https://api.github.com/repos/$owner/$repo/commits/$new_rev" \
  | jq -r '.commit.committer.date' | cut -dT -f1)
new_version="0-unstable-${commit_date}"

echo "[lsm-installer] $cur_rev -> $new_rev ($new_version)"
[[ -n ${DRY_RUN:-} ]] && exit 0

prefetch=$(nix store prefetch-file --unpack --json \
  "https://github.com/$owner/$repo/archive/${new_rev}.tar.gz")
new_hash=$(printf '%s' "$prefetch" | jq -r .hash)

sed -i "s|rev = \"$cur_rev\";|rev = \"$new_rev\";|" "$file"
sed -i "s|hash = \"[^\"]*\";|hash = \"$new_hash\";|" "$file"
sed -i "s|version = \"$cur_version\";|version = \"$new_version\";|" "$file"

if [[ -n ${CI:-} ]]; then
  git add "$file"
  git -c user.name="github-actions[bot]" \
      -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
      commit -m "lsm-installer: $cur_version -> $new_version"
fi
