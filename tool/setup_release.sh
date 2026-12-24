#!/usr/bin/env bash
# Run once on your own computer: makes the key that signs every release and the
# token that publishes it, and stores both in GitHub. Nothing secret is printed.
# Usage: bash tool/setup_release.sh
set -euo pipefail
umask 077
repo=gurukannan22/my-kanakupulla
dir="$HOME/kanakupulla-release-key"
store="$dir/release.p12"

if [ -e "$store" ]; then
  echo "Using the key already in $dir"
else
  mkdir -p "$dir"
  openssl rand -hex 24 > "$dir/password.txt"
  openssl req -x509 -newkey rsa:4096 -sha256 -days 18250 -nodes \
    -subj '/CN=Kanakupulla' -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>/dev/null
  openssl pkcs12 -export -name kanakupulla -inkey "$dir/key.pem" -in "$dir/cert.pem" \
    -passout "file:$dir/password.txt" -out "$store.new"
  rm "$dir/key.pem"
  mv "$store.new" "$store"
  echo "Made the release key in $dir"
fi
[ -e "$dir/token.txt" ] || openssl rand -hex 32 > "$dir/token.txt"

value() {
  case $1 in
    RELEASE_KEYSTORE_BASE64) base64 < "$store" | tr -d '\n' ;;
    RELEASE_KEYSTORE_PASSWORD) tr -d '\n' < "$dir/password.txt" ;;
    APP_RELEASE_TOKEN) tr -d '\n' < "$dir/token.txt" ;;
  esac
}
names='RELEASE_KEYSTORE_BASE64 RELEASE_KEYSTORE_PASSWORD APP_RELEASE_TOKEN'

if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  for name in $names; do value "$name" | gh secret set "$name" --repo "$repo"; done
else
  page="https://github.com/$repo/settings/secrets/actions/new"
  echo
  echo "Add three secrets at $page"
  open "$page" 2>/dev/null || true
  for name in $names; do
    value "$name" | pbcopy
    echo
    echo "The value is copied. Make a secret named $name, paste it and save."
    read -r -p 'Press Return when it is saved. '
  done
  printf '' | pbcopy
fi

hash=$(tr -d '\n' < "$dir/token.txt" | openssl dgst -sha256 | sed 's/.*= *//')
sha1=$(openssl x509 -in "$dir/cert.pem" -noout -fingerprint -sha1 | sed 's/.*=//')
cat <<TEXT

Two things to paste:

1. Google Cloud, a new Android OAuth client, so that Google sign-in works
   Package name:  com.kanakupulla.app
   SHA-1:         $sha1

2. Supabase > SQL Editor, after the pull request is merged
   insert into private.app_release_key (token_sha256) values ('$hash')
   on conflict (id) do update set token_sha256 = excluded.token_sha256;

Keep a copy of the folder $dir somewhere safe, such as your password manager.
If this key is lost, nobody can update the app without installing it again.
TEXT
