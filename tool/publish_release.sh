#!/usr/bin/env bash
# Puts the built APK on the website and tells installed apps about it. Safe to
# run again for the same version if a step failed.
# Usage: tool/publish_release.sh <version code> <version name> <website folder>
# Needs GH_TOKEN (writes to the website repo), WEBSITE_REPO and PUBLISH_TOKEN.
set -euo pipefail
cd "$(dirname "$0")/.."
code=$1 name=$2 site=$3
apk=build/release/kanakupulla.apk
signer=$(cat build/release/signer)

known=$(jq -r '.signer // empty' "$site/release.json")
if [ -n "$known" ] && [ "$known" != "$signer" ]; then
  echo 'The signing key changed. Phones would refuse this update.' >&2
  exit 1
fi

python3 tool/release_notes.py > build/release/notes
sha=$(sha256sum "$apk" | cut -d' ' -f1)

# 1. The APK, on GitHub Releases.
if gh release view "v$name" --repo "$WEBSITE_REPO" >/dev/null 2>&1; then
  gh release upload "v$name" "$apk" --clobber --repo "$WEBSITE_REPO"
else
  gh release create "v$name" "$apk" --repo "$WEBSITE_REPO" --latest \
    --title "Kanakupulla $name" --notes-file build/release/notes
fi

# 2. The website's details.
jq -n --argjson code "$code" --arg name "$name" --arg sha "$sha" \
  --arg signer "$signer" --argjson size "$(stat -c %s "$apk")" \
  --arg date "$(date -u +%F)" --rawfile notes build/release/notes \
  '{code: $code, name: $name, date: $date, size: $size, sha256: $sha,
    signer: $signer, notes: ($notes | rtrimstr("\n"))}' > "$site/release.json"
if [ -n "$(git -C "$site" status --porcelain release.json)" ]; then
  git -C "$site" -c user.name='Kanakupulla release' \
    -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
    commit -qm "Release $name" release.json
  git -C "$site" push -q
fi

# 3. Installed apps, last, so nobody is sent to a download that isn't there.
url=$(sed -nE "s/.*defaultValue: '(https:[^']*supabase\.co)'.*/\1/p" lib/data/supabase_config.dart)
key=$(sed -nE "s/.*defaultValue: '(sb_publishable_[^']*)'.*/\1/p" lib/data/supabase_config.dart)
jq -n --arg token "$PUBLISH_TOKEN" --argjson code "$code" --arg name "$name" \
  --rawfile notes build/release/notes \
  --arg page "${WEBSITE_URL:-https://github.com/$WEBSITE_REPO/releases/latest}" \
  '{p_token: $token, p_code: $code, p_name: $name,
    p_notes: ($notes | rtrimstr("\n")), p_download_url: $page}' |
  curl --silent --show-error --fail-with-body --retry 3 \
    -H "apikey: $key" -H 'Content-Type: application/json' \
    --data-binary @- "$url/rest/v1/rpc/publish_app_release"
echo "Published $name ($code)."
