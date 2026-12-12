#!/usr/bin/env bash
# Bumps version + hashes for every packages/*.nix that fetches from GitHub
# releases, plus ladybird's RPM from the yum repo at rpm.ladybird.org.
# A package may have several versioned assets (url + hash pairs); all of them are
# refreshed, as long as they point at the same repository.
#
# A `# updater: prerelease` line makes a package track the newest release
# whether it is stable or a prerelease (upstream nightlies); /releases/latest
# alone would never return the prereleases.
# A `# updater: newest` line makes a package track the highest version, where a
# prerelease (-rc1, -nightly.DATE) only wins if its base version is newer than
# the latest stable (0.1.58-nightly beats 0.1.57, but 0.1.58 beats 0.1.58-nightly).
# Unlike `prerelease` this compares versions, not publish dates, so a late stable
# patch for an older line never downgrades. A release whose assets aren't
# downloadable yet (nightly published before upload finished) is skipped until
# the next run.
# A `pkgver = "...";` line (used by Arch-style asset names) is synced with
# `version` with dashes stripped, e.g. 0.5.0-nightly.X -> 0.5.0nightly.X.
#
# DRY_RUN=1 ./scripts/update.sh   -> only report what would change
set -euo pipefail
cd "$(dirname "$0")/.."

re='github\.com/([^/]+)/([^/]+)/releases/download/([^$]*)\$\{version\}'

# jq program for `# updater: newest` (takes --arg p <tag prefix>): pick the
# highest version by semver-style precedence among non-draft releases. Sort key is
# [major, minor, patch, extra, stable?(1)/pre?(0), prerelease ids...], so a
# prerelease sorts below its own base version but above older stables.
read -r -d '' NEWEST_JQ <<'JQ' || true
def key($t):
  ($t | ltrimstr($p)) as $v
  | ($v | capture("^(?<base>[0-9]+(\\.[0-9]+)*)(?<rest>.*)$")) as $m
  | ((($m.base | split(".") | map(tonumber)) + [0,0,0,0]) | .[0:4]) as $b
  | if ($m.rest | startswith("-"))
    then $b + [0] + ($m.rest[1:] | split("[.-]"; null)
                     | map(if test("^[0-9]+$") then tonumber else . end))
    else $b + [1] end;
[ .[]
  | select(.draft == false)
  | select(.tag_name | ltrimstr($p) | test("^[0-9]+(\\.[0-9]+)*"))
  | {tag: .tag_name, k: key(.tag_name)} ]
| max_by(.k) | .tag // empty
JQ

commit_bump() {
  [[ -n ${CI:-} ]] || return 0
  git add "$1"
  git -c user.name="github-actions[bot]" \
      -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
      commit -m "$2"
}

# Print a .deb's Version field. dpkg-deb isn't available on NixOS, so read the
# ar archive and control.tar.* with Python instead.
deb_version() {
  python3 - "$1" <<'PY'
import io, sys, tarfile

data = open(sys.argv[1], "rb").read()
if data[:8] != b"!<arch>\n":
    sys.exit(1)
pos = 8
while pos + 60 <= len(data):
    header = data[pos:pos + 60]
    pos += 60
    name = header[:16].decode("ascii", "replace").strip()
    size = int(header[48:58].decode("ascii").strip())
    member = data[pos:pos + size]
    pos += size + (size & 1)
    if not name.startswith("control.tar"):
        continue
    with tarfile.open(fileobj=io.BytesIO(member), mode="r:*") as archive:
        for entry in archive.getmembers():
            if entry.name.lstrip("./") != "control":
                continue
            for line in archive.extractfile(entry).read().decode().splitlines():
                if line.startswith("Version:"):
                    print(line.split(":", 1)[1].strip())
                    sys.exit(0)
sys.exit(1)
PY
}

# Ladybird publishes RPMs into an R2 yum repo (no directory listing). The
# repodata primary.xml.gz lists every release; pick the newest x86_64 binary
# (not debuginfo) and print "version<TAB>relative href".
ladybird_latest() {
  local repomd primary xml entry
  repomd=$(curl -fsSL https://rpm.ladybird.org/repodata/repomd.xml)
  primary=$(printf '%s\n' "$repomd" | grep -o 'repodata/[^"]*-primary.xml.gz' | head -1)
  [[ -n $primary ]] || return 1
  xml=$(curl -fsSL "https://rpm.ladybird.org/$primary" | gzip -dc)
  entry=$(printf '%s\n' "$xml" | awk '
    /<package type="rpm">/ { name = ""; ver = ""; href = "" }
    /<name>/ {
      name = $0; sub(/.*<name>/, "", name); sub(/<\/name>.*/, "", name)
    }
    /<version / {
      ver = $0; sub(/.*ver="/, "", ver); sub(/".*/, "", ver)
    }
    /<location href=/ {
      href = $0; sub(/.*href="/, "", href); sub(/".*/, "", href)
    }
    /<\/package>/ {
      if (name == "ladybird" && href ~ /x86_64\.rpm$/) print ver "\t" href
    }
  ' | sort -V | tail -1)
  [[ -n $entry ]] || return 1
  printf '%s\n' "$entry"
}

for file in packages/*.nix; do
  name=$(basename "$file" .nix)
  # grep exits 1 on no match (e.g. packages that don't fetch anything, like
  # browser-ext-sync), which would kill the script under pipefail.
  urls=$(grep -oP '^\s*url = "\K[^"]+' "$file" || true)
  cur=$(grep -oP '^\s*version = "\K[^"]+' "$file" | head -1 || true)

  # Ladybird is an RPM from rpm.ladybird.org, not a GitHub release.
  if grep -q 'rpm\.ladybird\.org/packages/ladybird-' "$file"; then
    entry=$(ladybird_latest) || {
      echo "[$name] couldn't read Ladybird repodata, skipping"
      continue
    }
    IFS=$'\t' read -r new href <<<"$entry"

    if [[ -z $new || $new == "$cur" ]]; then
      echo "[$name] up to date ($cur)"
      continue
    fi

    echo "[$name] $cur -> $new"
    [[ -n ${DRY_RUN:-} ]] && continue

    # Keep the ${version} interpolation in the URL, but follow an RPM release
    # bump (e.g. -1.fc44 -> -2.fc44) if upstream changes it.
    old_url=$(printf '%s\n' "$urls" | head -1)
    old_rel=$(printf '%s' "$old_url" | sed -E 's|.*\$\{version\}-||; s|\.x86_64\.rpm$||')
    rel=$(printf '%s' "$href" | sed -E "s|^packages/ladybird-${new}-||; s|\.x86_64\.rpm$||")

    new_url="https://rpm.ladybird.org/$href"
    new_hash=$(nix store prefetch-file --json "$new_url" | jq -r .hash)

    if [[ $old_rel != "$rel" ]]; then
      OLD_REL=$old_rel NEW_REL=$rel perl -0pi -e \
        's|-\Q$ENV{OLD_REL}\E\.x86_64\.rpm|-$ENV{NEW_REL}.x86_64.rpm|' "$file"
    fi
    URL=$old_url NEW_HASH=$new_hash perl -0pi -e \
      's|(\Q$ENV{URL}\E.*?hash = ")[^"]+(")|${1}$ENV{NEW_HASH}${2}|s' "$file"
    sed -i "s|version = \"$cur\";|version = \"$new\";|" "$file"

    commit_bump "$file" "$name: $cur -> $new"
    continue
  fi

  # Free Download Manager has no GitHub releases and serves a versionless
  # "latest" .deb. Its download page lists the SHA256; only download the 44 MB
  # deb when that changes, then read the version from its control file.
  if grep -q 'files2\.freedownloadmanager\.org/6/latest/freedownloadmanager\.deb' "$file"; then
    old_hash=$(grep -oP '^\s*hash = "\K[^"]+' "$file" | head -1)
    new_hex=$(curl -fsSL https://www.freedownloadmanager.org/download-fdm-for-linux.htm |
      perl -0777 -ne 'print $1 if m{freedownloadmanager\.deb.*?sha-hash[^>]*>\s*([0-9a-f]{64})}s')
    if [[ -z $new_hex ]]; then
      echo "[$name] couldn't read upstream SHA256, skipping"
      continue
    fi
    new_hash=$(python3 -c 'import base64, sys; print("sha256-" + base64.b64encode(bytes.fromhex(sys.argv[1])).decode())' "$new_hex")

    if [[ $new_hash == "$old_hash" ]]; then
      echo "[$name] up to date ($cur)"
      continue
    fi
    if [[ -n ${DRY_RUN:-} ]]; then
      echo "[$name] $cur -> new upstream .deb ($new_hex)"
      continue
    fi

    tmp=$(mktemp)
    if ! curl -fsSL https://files2.freedownloadmanager.org/6/latest/freedownloadmanager.deb -o "$tmp"; then
      echo "[$name] download failed, skipping"
      rm -f "$tmp"
      continue
    fi
    actual_hex=$(sha256sum "$tmp" | cut -d' ' -f1)
    new=$(deb_version "$tmp") || new=""
    rm -f "$tmp"
    if [[ $actual_hex != "$new_hex" ]]; then
      echo "[$name] download page and .deb disagree, skipping"
      continue
    fi
    if [[ -z $new ]]; then
      echo "[$name] couldn't read the new .deb version, skipping"
      continue
    fi
    if [[ $new == "$cur" ]]; then
      echo "[$name] same version with a new hash, updating"
    else
      echo "[$name] $cur -> $new"
    fi

    sed -i "s|version = \"$cur\";|version = \"$new\";|" "$file"
    HASH=$old_hash NEW_HASH=$new_hash perl -0pi -e \
      's|hash = "\Q$ENV{HASH}\E"|hash = "$ENV{NEW_HASH}"|' "$file"

    commit_bump "$file" "$name: $cur -> $new"
    continue
  fi

  first_url=""
  while IFS= read -r url; do
    if [[ $url =~ $re ]]; then
      first_url=$url
      owner=${BASH_REMATCH[1]}; repo=${BASH_REMATCH[2]}; prefix=${BASH_REMATCH[3]}
      break
    fi
  done <<<"$urls"

  if [[ -z $first_url ]]; then
    echo "[$name] url isn't a GitHub release pattern, skipping"
    continue
  fi

  newest_mode=""
  if grep -q '^# updater: newest' "$file"; then
    newest_mode=1
    tag=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} \
      "https://api.github.com/repos/$owner/$repo/releases?per_page=100" |
      jq -r --arg p "$prefix" "$NEWEST_JQ")
  elif grep -q '^# updater: prerelease' "$file"; then
    # Track stable and prerelease tags alike and take whichever was published
    # last. (/releases/latest hides prereleases, so list all releases instead.)
    tag=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} \
      "https://api.github.com/repos/$owner/$repo/releases?per_page=100" |
      jq -r '[.[] | select(.draft == false)
              | {tag: .tag_name, at: (.published_at // .created_at)}]
             | sort_by(.at) | last | .tag // empty')
  else
    tag=$(curl -fsSL ${GH_TOKEN:+-H "Authorization: Bearer $GH_TOKEN"} \
      "https://api.github.com/repos/$owner/$repo/releases/latest" | jq -r .tag_name)
  fi
  new=${tag#"$prefix"}

  if [[ -z $new || $new == "null" || $new == "$cur" ]]; then
    echo "[$name] up to date ($cur)"
    continue
  fi

  echo "[$name] $cur -> $new"
  [[ -n ${DRY_RUN:-} ]] && continue

  # Arch-style asset versions drop the dash from the release tag.
  old_pkgver=""
  if grep -q '^\s*pkgver = "' "$file"; then
    old_pkgver=$(grep -oP '^\s*pkgver = "\K[^"]+' "$file" | head -1)
    new_pkgver=${new//-/}
  fi

  # Nightlies are often published before their assets finish uploading. nix store
  # prefetch-file would fail and abort the whole run, so check first (a 1-byte
  # range request, since HEAD can be refused by the asset CDN) and retry later.
  if [[ -n $newest_mode ]]; then
    missing=""
    while IFS= read -r url; do
      [[ $url =~ $re ]] || continue
      [[ ${BASH_REMATCH[1]} == "$owner" && ${BASH_REMATCH[2]} == "$repo" ]] || continue
      chk=${url//'${version}'/$new}
      [[ -n $old_pkgver ]] && chk=${chk//'${pkgver}'/$new_pkgver}
      curl -fsSL -r 0-0 -o /dev/null "$chk" || missing=$chk
    done <<<"$urls"
    if [[ -n $missing ]]; then
      echo "[$name] $new is published but $missing isn't downloadable yet, skipping"
      continue
    fi
  fi

  # Update every versioned asset from this repo and the hash that follows it.
  while IFS= read -r url; do
    [[ $url =~ $re ]] || continue
    [[ ${BASH_REMATCH[1]} == "$owner" && ${BASH_REMATCH[2]} == "$repo" ]] || continue

    new_url=${url//'${version}'/$new}
    [[ -n $old_pkgver ]] && new_url=${new_url//'${pkgver}'/$new_pkgver}
    new_hash=$(nix store prefetch-file --json "$new_url" | jq -r .hash)
    URL=$url NEW_HASH=$new_hash perl -0pi -e \
      's|(\Q$ENV{URL}\E.*?hash = ")[^"]+(")|${1}$ENV{NEW_HASH}${2}|s' "$file"
  done <<<"$urls"

  sed -i "s|version = \"$cur\";|version = \"$new\";|" "$file"
  [[ -n $old_pkgver ]] && sed -i "s|pkgver = \"$old_pkgver\";|pkgver = \"$new_pkgver\";|" "$file"

  commit_bump "$file" "$name: $cur -> $new"
done
