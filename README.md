# amiga-dev

The shared cross-compiler + test-harness toolchain image for classic AmigaOS
projects: one versioned `ghcr.io/sidick/amiga-dev` image (amd64 + arm64),
built natively per architecture, so a downstream project's CI is a ~10-line
caller and a toolchain upgrade is one tag bump. See
[`docs/phase0-decisions.md`](docs/phase0-decisions.md) for the reasoning
behind what is and isn't in this image.

## What's inside

Run `scripts/print-pins.sh` for the exact, current pins — that's the source
of truth; nothing here is hand-copied because hand-copied version lists go
stale the moment a pin moves. In short:

- Two m68k-amigaos cross-compilers, each built in the Dockerfile's own
  builder stages with the NDK 3.2 and the standard SDKs (`make all-sdk`):
  GCC 16.2 from AmigaPorts'
  [`v16.2-rc28`](https://github.com/AmigaPorts/m68k-amigaos-gcc/releases/tag/v16.2-rc28)
  at `/opt/amiga-16.2` (the default: `/opt/amiga` points at it), and GCC
  6.5.0b from [Bebbo's amiga-gcc](https://franke.ms/git/bebbo/amiga-gcc) at
  `/opt/amiga-6.5.0b`, plus the extra SDKs in `sdks/`. Use 6.5.0b with
  `PATH=/opt/amiga-6.5.0b/bin:$PATH` (and `-noixemul` for a libnix binary).
  16.2's libnix (`-mcrt=nix20`, `-noixemul`) does not link on rc28; use its
  default newlib crt.
- `lha` and `gencrc`, built from pinned commits.
- [`volamos`](https://github.com/sidick/volamos), the API-level AmigaOS
  runtime for running m68k CLI binaries on the host (copied from its own
  image), the default runner. amitools' `vamos` is installed alongside it
  for comparing the two.
- `amitools[vamos]` (`vamos`, `xdftool`, `romtool`, `rdbtool`, ...), pinned
  to a specific PyPI release (needed by 2+ downstream repos' host-side
  tests).
- `mesa-vulkan-drivers` (lavapipe), for Copperline's headless Vulkan init
  (needed by 2+ downstream repos' on-target smoke tests).
- Copperline, on `PATH` at `/opt/copperline/bin/copperline`.

## Pin-bump procedure

Every pin is an `ARG` near the top of the `Dockerfile` (or, for extra SDKs,
the top of its `sdks/<name>.sh`), and `scripts/print-pins.sh` lists them.
Renovate raises PRs for the annotated ones (Copperline, amitools, base
image, AmiSSL, the `volamos` stage's tag and digest); the rest are bumped by
hand:

- **GCC 6.5.0b build system:** `BEBBO_AMIGA_GCC_COMMIT` (amiga-gcc itself)
  and `pins/gcc6-modules.txt` (the commit of every module it clones, since
  amiga-gcc has no release tags). To move: set the new commit, empty the
  module lines of the pins file, build once (module heads are used), and
  copy the module lines from the built image's manifest back in:
  `docker run --rm amiga-dev:local cat /opt/amiga-6.5.0b/MANIFEST.txt`.
- **GCC 16.2:** `GCC16_RELEASE_TAG` (and `GCC16_VERSION` for the prefix
  name); the release tag fixes every module.
- **`lha` / `gencrc`:** `LHA_COMMIT` / `GENCRC_COMMIT`.
- **Extra SDKs:** version *and* `*_SHA256` in the SDK's script.

After bumping any pin: build locally first (below), then land it on `main`.
`auto-release.yml` tags the next patch version for you (any push to `main`
touching `Dockerfile`, `sdks/`, `pins/` or `scripts/` - i.e. anything that
changes the image's contents, so a merged Renovate PR releases itself) and
calls `publish.yml`, which builds both architectures natively, runs the smoke
tests, checks the cross-arch reproducibility gate, and (only if all of that
passes) publishes the multi-arch manifest and moves the floating
`vX`/`vX.Y`/`latest` tags.

Auto-release only ever moves the patch component. For a minor or major bump,
or to republish after a docs/CI-only change, push the `vX.Y.Z` tag by hand -
`publish.yml` still runs off a pushed `v*` tag, and off `workflow_dispatch`
for a pre-release dry run (`v2.1.0-rc1`, which doesn't move the floating
tags).

### Adding an SDK

Drop `sdks/<name>.sh` in place (see `sdks/amissl.sh`): pin a version and a
SHA-256, `. lib.sh`, then `fetch_lha` / `install_tree`. `install-all.sh`
picks it up. The NDK and the standard SDKs come from the compiler's own
`make all-sdk` and don't belong there.

## Provenance and source

Each compiler prefix carries a `MANIFEST.txt`
(`/opt/amiga-6.5.0b/MANIFEST.txt`, `/opt/amiga-16.2/MANIFEST.txt`): the
commit of amiga-gcc and of every module it was built from, and the SHA-256
of every SDK archive it downloaded. The matching source, one `.tar.xz` per
repository named `gcc-<version>-<module>.tar.xz`, is attached to each GitHub
release with a `SHA256SUMS` file. To produce the archives locally:
`docker buildx build --target sources -o type=local,dest=out .`

## Building locally on the Mac

Docker Desktop on Apple Silicon runs the `linux/arm64` daemon natively, so a
local build exercises the same arm64 path CI does - debug Dockerfile
breakage here, not through CI logs:

```sh
docker build -t amiga-dev:local .
```

The `gcc6-src` stage can be built on its own (`--target gcc6-src`) to get a
shell in the fetched source tree when the toolchain build fails; the
toolchain's own logs are in `log/` there. Note the toolchain Makefile races
under `make -j` (binutils/gdb installs against libnix, and `all-sdk`
against itself), which is why the Dockerfile orders those steps.

Pulling the published image is architecture-transparent - Docker resolves
the right manifest automatically:

```sh
docker pull ghcr.io/sidick/amiga-dev:v1   # arm64 natively on the Mac, amd64 in CI
```

## Consuming this image

Downstream project CI should pin a specific `vX.Y.Z` (or float on `vX` once
the toolchain has proven stable) - see `sidick/amiga-workflows` for the
reusable `build-test.yml` that wraps this image behind the verb contract
(`make build` / `test-host` / `test-target` / `lint` / `dist`).
