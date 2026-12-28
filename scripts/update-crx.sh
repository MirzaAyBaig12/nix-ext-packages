#!/usr/bin/env bash
# Refreshes crx.json (browser extensions used with nixium). In CI each .crx is
# also mirrored to the `crx` release, so pinned versions never disappear.
set -euo pipefail
cd "$(dirname "$0")/.."

store() { echo "https://clients2.google.com/service/update2/crx?response=redirect&acceptformat=crx3&prodversion=999&x=id%3D$1%26uc"; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
[[ -f crx.json ]] || echo '{}' >crx.json

while read -r name id; do
  if [[ $name == ublock-origin ]]; then
    # MV2 uBO isn't on the Web Store
    tag=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} https://api.github.com/repos/gorhill/uBlock/releases/latest | jq -r .tag_name) || continue
    src="https://github.com/gorhill/uBlock/releases/download/$tag/uBlock0_$tag.chromium.crx"
  else
    src=$(store "$id")
  fi
  curl -fsSL -o "$tmp/$name.crx" "$src" || { echo "[$name] download failed, keeping old"; continue; }
  version=$(python3 -c 'import json,sys,zipfile; print(json.loads(zipfile.ZipFile(sys.argv[1]).read("manifest.json").decode("utf-8-sig"))["version"])' "$tmp/$name.crx") || continue
  url=$src

  if [[ -n ${GITHUB_ACTIONS:-} ]]; then
    asset="$name-$version.crx"
    gh release view crx >/dev/null 2>&1 || gh release create crx --latest=false --title "CRX mirror" --notes "Pinned browser extensions"
    url="https://github.com/$GITHUB_REPOSITORY/releases/download/crx/$asset"
    if ! gh release view crx --json assets -q '.assets[].name' | grep -qxF "$asset"; then
      cp "$tmp/$name.crx" "$tmp/$asset"
      gh release upload crx "$tmp/$asset"
    fi
    # hash what's actually mirrored: the store can re-sign the same version
    curl -fsSL -o "$tmp/$name.crx" "$url"
  fi

  hash=$(nix hash file --sri --type sha256 "$tmp/$name.crx")
  jq --arg n "$name" --arg id "$id" --arg v "$version" --arg u "$url" --arg h "$hash" \
    '.[$n] = { id: $id, version: $v, url: $u, hash: $h }' crx.json >"$tmp/crx.json"
  cp "$tmp/crx.json" crx.json
done <<'LIST'
stylus clngdbkpkpeebahjckkjfobafhncgmne
proton-pass ghmbeldphafepmbegfdlkpapadhbakde
modern-wikipedia emdkdnnopdnajipoapepbeeiemahbjcn
fdm ahmpjcflkgiildlgicmcieglgoilbfdp
save-as-type kapklhhpcnelfhlendhjfhddcddfabap
violentmonkey jinjaccalgkegednnccohejagnlnfdag
shimmer-tab acgnlhjcipkagocfggidelbghodlddmm
ublock-origin fkgkibajhfbepljeaefdnfnegdcjomkh
LIST

if [[ -n ${GITHUB_ACTIONS:-} && -n $(git status --porcelain crx.json) ]]; then
  git add crx.json
  git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit -m "crx: update browser extensions"
fi
