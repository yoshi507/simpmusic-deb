# simpmusic-deb

An unofficial `.deb` package of [SimpMusic](https://github.com/maxrave-dev/SimpMusic)
for Debian, Ubuntu and Linux Mint (amd64), because upstream publishes a Linux
AppImage but no `.deb`.

SimpMusic is a free and open-source YouTube Music client (Spotify-style
features, SponsorBlock, ReturnYouTubeDislike) built with Compose
Multiplatform. The app is by the SimpMusic project and licensed
[GPL-3.0](https://github.com/maxrave-dev/SimpMusic/blob/main/LICENSE); this
repo only contains the packaging. Corresponding source for each packaged
version is on the
[upstream releases page](https://github.com/maxrave-dev/SimpMusic/releases).

## Install

Download the `.deb` from this repo's
[Releases](https://github.com/yoshi507/simpmusic-deb/releases), then:

```bash
cd ~/Downloads
sha256sum -c simpmusic_2.9.0-1_amd64.deb.sha256   # optional but recommended
sudo apt install ./simpmusic_2.9.0-1_amd64.deb
simpmusic
```

It installs to `/opt/simpmusic` with a `simpmusic` launcher in `/usr/bin`, a
desktop entry, and the upstream icon. The upstream AppImage is extracted at
build time, so **FUSE is not needed** at runtime. The bundled Java runtime
and libmpv come from upstream; the package only depends on common system
libraries (libc, libstdc++, libGL, X11, fontconfig).

Uninstall:

```bash
sudo apt remove simpmusic
```

## How it's built (reproducible)

`build.sh` pins one upstream release and verifies it before packaging:

- Upstream: `maxrave-dev/SimpMusic` **v2.9.0**, asset `SimpMusic-x86_64.AppImage`
- SHA-256: `491f1fedbf035e32ca11507a39a4c27bc8eb956127957a86f91b56417ebab104`
  (the digest published on the upstream GitHub release; the build fails if
  the download doesn't match)

Build it yourself:

```bash
bash build.sh
ls dist/   # simpmusic_2.9.0-1_amd64.deb + .sha256
```

Needs: `bash`, `curl`, `sha256sum`, `dpkg-deb` (any Debian/Ubuntu/Mint).
The download is cached in `.build/cache/` and re-verified on every run.

CI (`.github/workflows/build.yml`) builds the `.deb` on every push to `main`,
on version tags (`v*`), and on manual dispatch; tag builds (or a dispatch
with "publish release" ticked) attach the `.deb` and its checksum to a
GitHub release.

## Updating to a new upstream version

1. On the [upstream releases page](https://github.com/maxrave-dev/SimpMusic/releases),
   note the new version and the `sha256:` digest of `SimpMusic-x86_64.AppImage`.
2. In `build.sh`, update `UPSTREAM_VERSION` and `APPIMAGE_SHA256`, and set
   `SOURCE_DATE_EPOCH` to the upstream release date (`date -u -d '<date>' +%s`).
3. Update the version in this README, commit, and push a matching tag
   (e.g. `v2.9.0`) — or run the workflow manually with "publish release".

## Notes

- amd64 only: upstream's Linux build is x86_64 (they say ARM64 users should
  use the x64 build).
- The desktop app is upstream's "Full" build (Sentry crash reports/usage
  stats, Google Cast, Last.fm, Discord) — same as their AppImage. Usage
  statistics can be turned off in Settings › About us.
- Earlier releases in this repo (e.g. the manual 2.5.0 `.deb`) were built by
  hand with no script or checksum; everything from 2.7.0-1 on is built by
  the script above in CI.
- Packaging scripts in this repo are MIT licensed; the packaged app remains
  GPL-3.0.
