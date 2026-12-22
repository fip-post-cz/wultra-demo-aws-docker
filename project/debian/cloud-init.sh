#!/bin/bash

# Terraform template, only ${release_url} is replaced. Everything else is in the release, see release/install.sh.

set -euxo pipefail

export DEBIAN_FRONTEND="noninteractive"

apt-get update
apt-get -y -o DPkg::Lock::Timeout=300 install ca-certificates curl tar

mkdir -p /opt/powerauth
curl --fail --location --silent --show-error --retry 5 --retry-delay 3 --output /tmp/powerauth.tgz '${release_url}'
tar --extract --gzip --no-same-owner --file /tmp/powerauth.tgz --directory /opt/powerauth

bash /opt/powerauth/install.sh
