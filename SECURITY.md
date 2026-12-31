# Security

## Report a problem

Please don't open a public issue. [Report it privately](https://github.com/saad-rafeque/spendjar/security/advisories/new) and say how to reproduce it. Fixes go into the latest version only.

## Check a download

Install SpendJar only from [this repository's releases](https://github.com/saad-rafeque/spendjar/releases). GitHub shows the SHA-256 of each file there. Every official APK is signed with this certificate:

```
SHA-256: f8efae44abb103e49d18f805e5f5b6834589859d3b276898a4fe4939328ccd06
```

To check yours, run this with the Android SDK build tools:

```bash
apksigner verify --print-certs SpendJar-1.0.0.apk
```

## How updates are protected

The app downloads updates over HTTPS from this repository. Before opening Android's installer it checks the file's size, its SHA-256, the package name, the version and the signing key. Android then refuses any update signed with another key.

## Signing key

The signing key and its passwords are never stored in this repository. `.gitignore` blocks key files, and the release workflow reads them only from GitHub's encrypted secrets.
