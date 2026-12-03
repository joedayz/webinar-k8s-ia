#!/bin/bash
# Install gVisor (runsc + shim) on the node. Pinned release for repeatability.
set -euxo pipefail
GVISOR_RELEASE=20261123.2
ARCH=$(uname -m)
BASE=https://storage.googleapis.com/gvisor/releases/release/${GVISOR_RELEASE}/${ARCH}
if ! command -v bzip2 >/dev/null; then
  if command -v dnf >/dev/null; then dnf install -y bzip2; else apt-get update -q && apt-get install -y -q bzip2; fi
fi
cd /tmp
curl -fsSL --retry 5 -O ${BASE}/gvisor.tar.bz2 -O ${BASE}/gvisor.tar.bz2.sha512
sha512sum -c gvisor.tar.bz2.sha512
mkdir -p gv && tar xjf gvisor.tar.bz2 -C gv
install -m 0755 gv/runsc gv/containerd-shim-runsc-v1 /usr/local/bin/
mkdir -p /usr/local/bin/gvisor-bin && install -m 0755 gv/gvisor-bin/* /usr/local/bin/gvisor-bin/
