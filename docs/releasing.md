# Releasing the app

Merging to `main` releases the app. `.github/workflows/release.yml` runs the tests, builds a signed APK, publishes it and tells installed apps. A merge that only changes Markdown or `docs/` makes no release. **Actions > Release > Run workflow** makes one by hand.

| Step | Where |
| --- | --- |
| Version: name `1.0.<run>` (first two numbers from `pubspec.yaml`), code `100 + <run>` | `release.yml` |
| Signed build for 32- and 64-bit phones, app ID `com.kanakupulla.app`. Native code is compressed and emulator code left out, for a smaller download | `tool/build_release.sh`, `android/app/build.gradle.kts` |
| Release notes: titles of the merged pull requests, without the Jira key. **They are public.** | `tool/release_notes.py` |
| APK on GitHub Releases and `release.json` for the page | `tool/publish_release.sh`, repo `kanakupulla-web` |
| Newest version for installed apps | `publish_app_release` in Supabase, table `app_release` |
| Tag `v<name>` on the released commit | `release.yml` |

Until the secrets below exist, a merge runs the tests and makes no release.

## Set up once

1. Make `gurukannan22/kanakupulla-web` public, so that people can download without a GitHub account.
2. Run `bash tool/setup_release.sh` on your computer. It makes the signing key and the publishing token, saves them as the secrets `RELEASE_KEYSTORE_BASE64`, `RELEASE_KEYSTORE_PASSWORD` and `APP_RELEASE_TOKEN`, and prints the values for steps 4 and 5. **Keep a copy of the folder it makes.** Without that key, nobody can update the app without installing it again.
3. Make a [fine-grained token](https://github.com/settings/personal-access-tokens/new) for `kanakupulla-web` only, with **Contents: Read and write**. Save it in this repo as the secret `WEBSITE_TOKEN`. Releases stop when it expires.
4. In Google Cloud, in the project that holds the web client, add an **Android** OAuth client with package `com.kanakupulla.app` and the printed SHA-1. Google sign-in fails in released builds without it.
5. After the `app_release` migration is applied, run the printed SQL in Supabase.

The page is on Vercel at https://kanakupulla-web.vercel.app. If its address changes, update `WEBSITE_URL` in `release.yml`.

## Make an update required

In Supabase, open `app_release` and raise `oldest_allowed_code`. Apps below that code show only the update screen the next time they check, at most an hour after they are opened again. It can't be higher than `latest_code`. With no internet, the app still opens.

## Development builds

A build without `android/key.properties` uses the app ID `dev.local.finance_app` and the debug key. It installs beside the released app with its own data, and it never asks to update.

## If a release goes wrong

Re-run the failed run; each step can be repeated. An APK can't be replaced by an older version, so fix a bad release with a new merge.
