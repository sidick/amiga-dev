# syntax=docker/dockerfile:1
#
# Tool layer: everything downstream Amiga project CI needs beyond the raw
# m68k cross-compiler. The toolchain is built in this file's own builder
# stages (gcc6-*, below) and only /opt/amiga-* is copied out, so none of the
# multi-GB build tree ends up in the image. Only dependencies needed by two or
# more downstream repos live here - see docs/phase0-decisions.md, "Survey
# per-repo CI dependencies" for the rule and the survey behind it.

# GCC 6.5.0b, built straight from Bebbo's own amiga-gcc rather than through
# vendor/container-amiga-gcc (which no longer builds or tests 6.5.0b).
# amiga-gcc itself only has a master branch - "amiga6" is the branch of its
# gcc module, which its default-repos already selects. There are no release
# tags to pin to, so the pin is two-part: BEBBO_AMIGA_GCC_COMMIT fixes the
# build system, and pins/gcc6-modules.txt fixes every module it clones by
# commit. Every build writes MANIFEST.txt into its prefix (the commit of each
# module and the checksum of each downloaded SDK archive), and the `sources`
# stage below archives that same source for publishing.
FROM ubuntu:26.04 AS gcc6-src

ARG BEBBO_AMIGA_GCC_COMMIT=80301e3c11a2ba9a7db7ad1c08a7d899af86417f
ARG GCC6_VERSION=6.5.0b

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      autoconf automake bison bzip2 ca-certificates curl file flex g++ gcc \
      gettext git libgmp-dev libmpc-dev libmpfr-dev libncurses-dev \
      libreadline-dev make patch perl python3 rsync texinfo wget xz-utils && \
    rm -rf /var/lib/apt/lists/*

# SDK archives are fetched from the FAU Aminet mirror: aminet.net itself
# answers 502 for hours at a time, and a failed download costs the whole
# compiler build. The rewrite is of the download URLs only (the .sdk
# descriptors' Url lines, and 16.2's archive table, whose entries are also
# checked against a SHA-256).
#
# Source and build are separate stages so a failed `make all` can be debugged
# against the already-fetched tree (`--target gcc6-src`, then run make by
# hand and read log/*.log) without re-cloning every module.
WORKDIR /root/amiga-gcc
RUN git init -q . && \
    git fetch -q --depth 1 https://franke.ms/git/bebbo/amiga-gcc "${BEBBO_AMIGA_GCC_COMMIT}" && \
    git checkout -q FETCH_HEAD && \
    make -j "$(nproc)" update NDK=3.2 && \
    sed -i 's#^Url: https\?://\(www\.\)\?aminet.net/#Url: https://ftp.fau.de/aminet/#' sdk/*.sdk

# Check every module out at its pinned commit. A module missing from the
# tree, or a commit that can't be fetched, fails the build rather than
# silently building a different revision.
COPY pins/gcc6-modules.txt /pins.txt
RUN grep -v '^#' /pins.txt | while read -r name url commit; do \
      [ -z "$name" ] && continue; \
      [ -d "projects/$name/.git" ] || { echo "pin for unknown module $name" >&2; exit 1; }; \
      git -C "projects/$name" fetch -q origin "$commit" 2>/dev/null || git -C "projects/$name" fetch -q --unshallow origin; \
      git -C "projects/$name" checkout -q "$commit"; \
    done

COPY scripts/write-manifest.sh scripts/archive-sources.sh /usr/local/bin/

# Toolchain, SDKs and cleanup are one RUN on purpose: the out-of-tree build
# directory (build-*, several GB per compiler) is deleted in the same layer
# that created it, so it is never stored in the builder image or the build
# cache. Only the installed prefix remains; an SDK-script change (sdks/, a
# later layer) still doesn't rebuild GCC.
FROM gcc6-src AS gcc6
ARG GCC6_VERSION=6.5.0b
# binutils and gdb first. Both targets install gas/ld into the prefix, and
# under `make -j` the later install can land while libnix is already
# compiling: gcc then finds no `as` at its prefix path ("error trying to exec
# .../m68k-amigaos/bin/as") or falls back to the host assembler ("unrecognized
# option '-m68020'"). The Makefile doesn't order the install against libnix.
# all-sdk is serial: under -j the SDK installs race each other (exit 2, no
# message); serially all 26 pass in a couple of minutes. It is retried because
# the SDKs download from aminet and friends, which answer 502 now and then;
# finished SDKs are skipped on the rerun.
RUN make -j "$(nproc)" binutils gdb NDK=3.2 PREFIX="/opt/amiga-${GCC6_VERSION}" && \
    make -j "$(nproc)" all NDK=3.2 PREFIX="/opt/amiga-${GCC6_VERSION}" && \
    { make all-sdk NDK=3.2 PREFIX="/opt/amiga-${GCC6_VERSION}" || \
      make all-sdk NDK=3.2 PREFIX="/opt/amiga-${GCC6_VERSION}" || \
      make all-sdk NDK=3.2 PREFIX="/opt/amiga-${GCC6_VERSION}"; } && \
    write-manifest.sh https://franke.ms/git/bebbo/amiga-gcc "/opt/amiga-${GCC6_VERSION}/MANIFEST.txt" && \
    rm -rf build build-* download

COPY sdks /root/sdks
RUN /root/sdks/install-all.sh "/opt/amiga-${GCC6_VERSION}"

# GCC 16.2, from a release of AmigaPorts/m68k-amigaos-gcc. The release tag
# pins the build system; `make v ref=` then pins every module it clones to
# the matching m68k-amigaos-gcc-<tag> tag, so no date pin is needed. Unlike
# the 6.5.0b prefix this one needs nothing from sdks/: the release's own sdk/
# directory covers AmiSSL, codesets, filesysbox and the CD32/CDTV kits.
FROM ubuntu:26.04 AS gcc16-src

ARG GCC16_RELEASE_TAG=v16.2-rc28

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      autoconf automake bison bzip2 ca-certificates curl file flex g++ gcc \
      gettext git gperf libgmp-dev libmpc-dev libmpfr-dev libncurses-dev \
      libreadline-dev make patch perl python3 rsync texinfo wget xz-utils && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /root/amiga-gcc
RUN git clone -q --depth 1 --branch "${GCC16_RELEASE_TAG}" \
      https://github.com/AmigaPorts/m68k-amigaos-gcc . && \
    make v ref="m68k-amigaos-gcc-${GCC16_RELEASE_TAG}" && \
    sed -i 's#https\?://\(www\.\)\?aminet.net/#https://ftp.fau.de/aminet/#' default-archives && \
    make -j "$(nproc)" update && \
    sed -i 's#^Url: https\?://\(www\.\)\?aminet.net/#Url: https://ftp.fau.de/aminet/#' sdk/*.sdk

COPY scripts/write-manifest.sh scripts/archive-sources.sh /usr/local/bin/

# Same single-RUN shape as gcc6, for the same reasons.
FROM gcc16-src AS gcc16
ARG GCC16_VERSION=16.2
RUN make -j "$(nproc)" binutils gdb PREFIX="/opt/amiga-${GCC16_VERSION}" && \
    make -j "$(nproc)" all PREFIX="/opt/amiga-${GCC16_VERSION}" && \
    { make all-sdk PREFIX="/opt/amiga-${GCC16_VERSION}" || \
      make all-sdk PREFIX="/opt/amiga-${GCC16_VERSION}" || \
      make all-sdk PREFIX="/opt/amiga-${GCC16_VERSION}"; } && \
    write-manifest.sh https://github.com/AmigaPorts/m68k-amigaos-gcc "/opt/amiga-${GCC16_VERSION}/MANIFEST.txt" && \
    rm -rf build build-* download

# The corresponding source of both toolchains: one .tar.xz per repository at
# the commit named in each prefix's MANIFEST.txt. Not part of the image; the
# publish workflow builds this target and attaches the archives to the
# release (`docker buildx build --target sources -o type=local,dest=out .`).
FROM gcc6-src AS gcc6-sources
ARG GCC6_VERSION=6.5.0b
RUN archive-sources.sh /out "gcc-${GCC6_VERSION}"

FROM gcc16-src AS gcc16-sources
ARG GCC16_VERSION=16.2
RUN archive-sources.sh /out "gcc-${GCC16_VERSION}"

FROM scratch AS sources
COPY --from=gcc6-sources /out/ /
COPY --from=gcc16-sources /out/ /

# lha and gencrc: small host tools downstream `make dist` / ROM-checksum steps
# call. Built here rather than taken from the toolchain prefix so they keep
# the /usr/bin/lha and /bin/gencrc locations projects already use.
FROM ubuntu:26.04 AS host-tools
ARG LHA_COMMIT=a1df017f297c4092dfab1deaf76340d014b765c7
ARG GENCRC_COMMIT=e6cb5f776841ebb56d514a1b79197a2b4a269115
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      autoconf automake build-essential ca-certificates git libtool && \
    rm -rf /var/lib/apt/lists/*
RUN git init -q /src/lha && cd /src/lha && \
    git fetch -q --depth 1 https://github.com/jca02266/lha.git "${LHA_COMMIT}" && \
    git checkout -q FETCH_HEAD && \
    autoreconf -vfi && ./configure --prefix=/usr && \
    make -j "$(nproc)" && make install DESTDIR=/out
# gencrc uses the non-standard `uint` typedef some libcs provide; glibc's
# strict mode doesn't.
RUN git init -q /src/gencrc && cd /src/gencrc && \
    git fetch -q --depth 1 https://github.com/mbtaylor1982/gencrc.git "${GENCRC_COMMIT}" && \
    git checkout -q FETCH_HEAD && \
    perl -pi -e 's/\buint\b/unsigned int/g' gencrc.c && \
    make && install -D -m 755 gencrc /out/usr/bin/gencrc

# volamos, the API-level AmigaOS runtime and this image's default runner
# (amitools' vamos is installed too, for comparison).
# Taken from its own multi-arch image (a single static musl binary, so it runs
# on this ubuntu base unchanged) rather than rebuilt; Renovate bumps the tag
# and digest like any other FROM.
FROM ghcr.io/sidick/volamos:v0.27.0@sha256:699828b9fffc177cf5da465b359785dfde061b661a41845283a1414ecaf95711 AS volamos

FROM ubuntu:26.04

ARG TARGETARCH
# renovate: datasource=github-releases depName=CopperlineHQ/Copperline extractVersion=^v(?<version>.+)$
ARG COPPERLINE_VERSION=1.5.0
# renovate: datasource=pypi depName=amitools
ARG AMITOOLS_VERSION=0.10.2
# Which compiler /opt/amiga (and so the default on PATH) points at.
ARG BUILD_GCC_VERSION=16.2

ENV DEBIAN_FRONTEND=noninteractive
ENV PATH=/opt/amiga/bin:/opt/copperline/bin:$PATH

# Host-side packages: the shared libraries the m68k-amigaos-gcc/gdb binaries
# link against (per `ldd`: gmp, mpc, mpfr, ncurses - libc/libstdc++ are in the
# base), plus what downstream repos use beyond the cross compiler (e.g. `make
# dist` autoreconf/gcc/make-builds a pinned lha from source; see docs/plan.md).
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      apt-utils ca-certificates curl file git python3 python3-pip srecord \
      wget autoconf automake bison flex g++ gcc gettext libgmpxx4ldbl \
      libmpfr6 libmpc3 libncurses-dev make patch perl unzip zip && \
    rm -rf /var/lib/apt/lists/*

COPY --from=gcc6 /opt/amiga-6.5.0b /opt/amiga-6.5.0b
COPY --from=gcc16 /opt/amiga-16.2 /opt/amiga-16.2
COPY --from=host-tools /out/usr/bin/lha /out/usr/bin/gencrc /usr/bin/
RUN ln -s /opt/amiga-${BUILD_GCC_VERSION} /opt/amiga

COPY --from=volamos /usr/local/bin/volamos /usr/local/bin/volamos

# amitools[vamos], pinned to a fixed release so the image has one reproducible
# version rather than "whatever HEAD was on build day". Needed by sana2loop (host
# tests) and amiauth (asm-crypto-tests) - two consumers, so it belongs here
# rather than as a repo-local pip install. vamos stays alongside volamos (the
# default runner here) so the two can be compared on the same binary. Its
# machine68k/musashi dependency has a C extension against Python.h - gcc is
# already installed above, but the Python headers aren't, so python3-dev is
# added just for this step and purged straight after since nothing at runtime
# needs it.
RUN apt-get update && \
    apt-get install -y --no-install-recommends python3-dev && \
    pip3 install --break-system-packages --force-reinstall "amitools[vamos]==${AMITOOLS_VERSION}" && \
    apt-get purge -y python3-dev && \
    apt-get autoremove -y && \
    rm -rf /var/lib/apt/lists/*

# Software Vulkan (lavapipe), for Copperline's headless wgpu init. Needed by
# sana2loop (copperline-smoke) and amiauth (gui-smoke) - two consumers.
RUN apt-get update && \
    apt-get install -y --no-install-recommends mesa-vulkan-drivers && \
    rm -rf /var/lib/apt/lists/*

# Copperline itself. amd64 uses the upstream prebuilt AppImage (fast, no
# Rust toolchain needed). arm64 has no Linux release asset upstream, so it's
# built from the tagged release source instead - see
# docs/phase0-decisions.md, "Resolve Copperline arm64". Both paths install
# into the same /opt/copperline/bin + share/copperline/aros layout that
# Copperline's own romsearch.rs looks for relative to the executable, so no
# COPPERLINE_AROS_DIR override is needed either way.
COPY scripts/install-copperline.sh /tmp/install-copperline.sh
RUN set -eu; \
    case "${TARGETARCH}" in \
      amd64) \
        apt-get update && \
        apt-get install -y --no-install-recommends \
          libasound2t64 libudev1 libx11-6 libxcursor1 libxrandr2 libxi6 \
          libxkbcommon0 libwayland-client0 && \
        rm -rf /var/lib/apt/lists/* && \
        /tmp/install-copperline.sh amd64 \
        ;; \
      arm64) \
        # curl/git/ca-certificates are kept installed (not purged below),
        # matching amd64 - which never purges them either, since they're
        # kept by the package list above. Both consumer
        # repos' `make dist` git-clones a pinned lha commit; parity here
        # means that works the same on a native arm64 Mac pull as it does
        # in amd64 CI, instead of only working on one architecture.
        build_only_deps="build-essential pkg-config \
          libasound2-dev libudev-dev libx11-dev libxcursor-dev \
          libxrandr-dev libxi-dev libxkbcommon-dev libwayland-dev" && \
        apt-get update && \
        apt-get install -y --no-install-recommends \
          curl git ca-certificates ${build_only_deps} && \
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
          | sh -s -- -y --profile minimal --default-toolchain stable && \
        . "$HOME/.cargo/env" && \
        /tmp/install-copperline.sh arm64 && \
        rustup self uninstall -y && \
        apt-get purge -y ${build_only_deps} && \
        apt-get install -y --no-install-recommends \
          libasound2t64 libudev1 libx11-6 libxcursor1 libxrandr2 libxi6 \
          libxkbcommon0 libwayland-client0 && \
        apt-get autoremove -y && \
        rm -rf /var/lib/apt/lists/* \
        ;; \
      *) \
        echo "unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 \
        ;; \
    esac && \
    rm /tmp/install-copperline.sh

LABEL org.opencontainers.image.title="amiga-dev"
LABEL org.opencontainers.image.description="Shared cross-compiler + test-harness toolchain for classic AmigaOS projects"
LABEL org.opencontainers.image.source="https://github.com/sidick/amiga-dev"
LABEL amiga-dev.copperline_version="${COPPERLINE_VERSION}"
LABEL amiga-dev.amitools_version="${AMITOOLS_VERSION}"
