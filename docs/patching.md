# Patching the app with Shorebird

Shorebird sends small fixes to an app that is installed already, without a new download. The free plan has 5,000 patch installs a month.

## Once

1. Make a free account at https://console.shorebird.dev.
2. There, under Settings, Service accounts, create a service account with the role App Manager, and an API key for it. The key is shown once.
3. On GitHub, under Settings, Secrets and variables, Actions, add it as the repository secret `SHOREBIRD_TOKEN`. Never put it in a file or a message.
4. GitHub only shows the button for a workflow that is on the default branch, so `.github/workflows/shorebird.yml` has to be merged first.
5. Run the workflow `shorebird` with `first`. Commit the `shorebird.yaml` and `pubspec.yaml` it gives back. The id in it is not secret, and it must never change.

## Each time

- `release` builds a version that can be patched. Raise `VERSION` in `shorebird.yml` and `app.yml`, the version in `pubspec.yaml` and `appVersion` first. Everybody installs this one as usual.
- `patch` sends the code of the branch it runs on to everybody who has the latest release. The app fetches it when it starts and uses it the next time it starts.

## What a patch can carry

| Can be patched | Needs a full release |
| --- | --- |
| Dart code: pages, texts in code, reading, sharing, the conversion list | Kotlin and C++ code, the manifest, permissions |
| On Android also texts, pictures and sounds in `assets` | On computers also the assets |
| Packages written only in Dart | Packages with native parts, new fonts, another Flutter version |

The signing key must stay the same, or phones refuse the next full version.

Builds from `app.yml` don't have Shorebird in them and can't be patched. They also have smaller numbers, so Android won't install them over a release from here.
