# syntax=docker/dockerfile:1

FROM ghcr.io/linuxserver/baseimage-alpine:3.24

# set version label
ARG BUILD_DATE
ARG VERSION
ARG OSCAM_VERSION
LABEL build_version="Linuxserver.io version:- ${VERSION} Build-date:- ${BUILD_DATE}"
LABEL maintainer="saarg"

ENV \
  MAKEFLAGS="-j4"

RUN \
  echo "**** install build packages ****" && \
  apk add --no-cache --virtual=build-dependencies \
    build-base \
    git \
    jq \
    libdvbcsa-dev \
    libusb-dev \
    linux-headers \
    openssl-dev \
    pcsc-lite-dev && \
  echo "**** install runtime packages ****" && \
  apk add --no-cache \
    ccid \
    curl \
    libdvbcsa \
    libusb \
    openssl \
    pcsc-lite \
    pcsc-lite-libs && \
  echo "**** compile oscam ****" && \
  if [ -z "${OSCAM_VERSION:-}" ]; then \
    OSCAM_VERSION=$(curl -fsSL --retry 3 --retry-delay 5 https://git.streamboard.tv/api/v4/projects/11/repository/tags | jq -r '.[0].name // empty' || true); \
  fi && \
  if [ -n "${OSCAM_VERSION:-}" ]; then \
    git clone --branch "${OSCAM_VERSION}" --depth 1 https://git.streamboard.tv/common/oscam /tmp/oscam; \
  else \
    git clone --depth 1 https://git.streamboard.tv/common/oscam /tmp/oscam; \
  fi && \
  cd /tmp/oscam && \
  ./config.sh \
    --enable all \
    --disable \
    CARDREADER_DB2COM \
    CARDREADER_INTERNAL \
    CARDREADER_STINGER \
    CARDREADER_STAPI \
    CARDREADER_STAPI5 \
    LCDSUPPORT \
    LEDSUPPORT \
    READ_SDT_CHARSETS \
    WITH_SIGNING && \
  make \
    CONF_DIR=/config \
    DEFAULT_PCSC_FLAGS="-I/usr/include/PCSC" \
    NO_PLUS_TARGET=1 \
    OSCAM_BIN=/usr/bin/oscam \
    pcsc-libusb && \
  echo "**** fix broken permissions from pcscd install ****" && \
  chown root:root \
    /usr/sbin/pcscd && \
  chmod 755 \
    /usr/sbin/pcscd && \
  echo "**** install PCSC drivers ****" && \
  if [ "$(uname -m)" = "x86_64" ]; then \
    mkdir -p /tmp/omnikey && \
    curl -fsSL --retry 4 --retry-delay 5 --connect-timeout 15 \
      -o /tmp/omnikey.tar.gz \
      "https://ci-tests.linuxserver.io/artifacts/ifdokccid_linux_x86_64-v4.2.8.tar.gz" && \
    tar xzf /tmp/omnikey.tar.gz -C /tmp/omnikey --strip-components=2 && \
    cd /tmp/omnikey && \
    ./install; \
  else \
    echo "Skipping x86_64 OmniKey driver on $(uname -m)"; \
  fi && \
  echo "**** fix group for card readers and add abc to dialout group ****" && \
  groupmod -g 24 cron && \
  groupmod -g 16 dialout && \
  usermod -a -G 16 abc && \
  printf "Linuxserver.io version: ${VERSION}\nBuild-date: ${BUILD_DATE}" > /build_version && \
  echo "**** cleanup ****" && \
  apk del --purge \
    build-dependencies && \
  rm -rf \
    /tmp/*

# copy local files
COPY root/ /

# Ports and volumes
EXPOSE 8888

VOLUME /config
