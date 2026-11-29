# FlareStore / AltStore source feed

This folder holds the auto-update feed for sideload stores (FlareStore, AltStore,
SideStore, Feather — they all read the same AltStore-style source JSON).

**Add this URL once in FlareStore (Store → Sources → Add):**

```
https://raw.githubusercontent.com/1ucent/GoGoBetter/main/ios/source/apps.json
```

FlareStore then:

* shows GoGoBetter in its store list,
* downloads `versions[0].downloadURL` (the GitHub release IPA) and signs it with
  your certificate,
* offers an update whenever `versions[0].version` is newer than the installed
  `CFBundleShortVersionString`.

`apps.json` is refreshed automatically by `.github/workflows/release.yml` on every
`v*` tag (version, date, size, download URL), so nothing needs editing by hand.

Notes:

* The IPA in Releases is **unsigned** — the store signs it at install time, so
  keep using the same certificate/profile to update in place.
* Bump `MARKETING_VERSION` in `ios/project.yml` before tagging; the version inside
  the IPA must match the release tag (`v1.6.0` → `1.6.0`).
* Raw GitHub URLs are cached for a few minutes; if a new release does not show up
  immediately in FlareStore, refresh the source again.
