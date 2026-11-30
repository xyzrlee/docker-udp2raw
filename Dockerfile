# syntax=docker/dockerfile:1
#
# Dockerfile for udp2raw
# - UDP2RAW_VERSION is required (build fails if not provided)
# - Builds default binary on all architectures
# - Additionally builds AES-NI (hw_aes) optimized binary on linux/amd64
# - Multi-arch ready (use with docker buildx)
# - Runs as root so that -a / iptables rules work reliably
#

# Required build argument – no default value
ARG UDP2RAW_VERSION

# ---------------------------------------------------------------------------
# Builder stage
# Note: Do NOT force --platform=$BUILDPLATFORM.
# With buildx the builder runs under the target platform (via QEMU when needed),
# so native `make` produces the correct binary for the target architecture.
# TARGETARCH is automatically provided by BuildKit/buildx.
# ---------------------------------------------------------------------------
FROM alpine AS builder

ARG UDP2RAW_VERSION
ARG TARGETARCH

# Fail fast if version was not supplied
RUN if [ -z "${UDP2RAW_VERSION}" ]; then \
      echo "ERROR: UDP2RAW_VERSION build argument is required." >&2; \
      echo "Usage: docker build --build-arg UDP2RAW_VERSION=<tag> ..." >&2; \
      exit 1; \
    fi

RUN set -ex \
    && apk update \
    && apk upgrade \
    && apk add --no-cache --virtual .build-deps \
         linux-headers \
         git \
         gcc \
         g++ \
         make \
    && mkdir -p /tmp/repo /out \
    && git clone --branch "${UDP2RAW_VERSION}" --depth 1 \
         https://github.com/wangyu-/udp2raw-tunnel.git /tmp/repo/udp2raw \
    && cd /tmp/repo/udp2raw \
    # Always build the default (static) binary
    && make \
    && install -m 0755 udp2raw /out/udp2raw \
    # On amd64 also build the AES-NI accelerated binary
    && if [ "${TARGETARCH}" = "amd64" ]; then \
         make amd64_hw_aes cc_amd64=g++; \
         install -m 0755 udp2raw_amd64_hw_aes /out/udp2raw_hw_aes; \
       fi

# ---------------------------------------------------------------------------
# Final runtime stage
# ---------------------------------------------------------------------------
FROM alpine

ARG UDP2RAW_VERSION
ARG TARGETARCH

LABEL org.opencontainers.image.title="udp2raw" \
      org.opencontainers.image.description="Docker image for udp2raw tunnel (default + optional AES-NI binary)" \
      org.opencontainers.image.source="https://github.com/xyzrlee/docker-udp2raw" \
      org.opencontainers.image.version="${UDP2RAW_VERSION}" \
      org.opencontainers.image.licenses="MIT"

# Copy binaries produced by the builder
COPY --from=builder /out/ /usr/local/bin/

COPY entrypoint.sh /entrypoint.sh

RUN set -ex \
    && apk add --no-cache \
         iptables \
         ip6tables \
         tini \
    && chmod +x /entrypoint.sh \
    # Sanity check (default binary)
    && udp2raw --help

# Run as root so that -a / --keep-rule (iptables) works without extra capability magic.
# The container is expected to be started with --network=host and --cap-add NET_ADMIN anyway.
USER root

ENTRYPOINT ["/sbin/tini", "--", "/entrypoint.sh"]
