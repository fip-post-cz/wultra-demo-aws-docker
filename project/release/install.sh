#!/bin/bash

# Installs Docker and starts the PowerAuth stack. Cloud-init runs it as root from the unpacked release.

set -euxo pipefail

BASE_PATH=$(readlink --canonicalize "${BASH_SOURCE[0]}")
BASE_DIRECTORY="${BASE_PATH%/*}"

export DEBIAN_FRONTEND="noninteractive"

DEBIAN_VERSION=$(source /etc/os-release ; echo "${VERSION_CODENAME}")

APT_OPTIONS=(-y -o DPkg::Lock::Timeout=300 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

apt-get update
apt-get "${APT_OPTIONS[@]}" dist-upgrade
apt-get "${APT_OPTIONS[@]}" install ca-certificates curl gnupg tar

cat > /etc/modules-load.d/containerd.conf <<EOF
overlay
EOF

modprobe overlay


install --directory --mode=0755 /etc/apt/keyrings
curl --location --fail --silent --show-error 'https://download.docker.com/linux/debian/gpg' | gpg --dearmor --yes --output '/etc/apt/keyrings/docker-apt-keyring.gpg'
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/docker-apt-keyring.gpg] https://download.docker.com/linux/debian ${DEBIAN_VERSION} stable" > /etc/apt/sources.list.d/docker.list

apt-get update
apt-get "${APT_OPTIONS[@]}" install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

cat > /etc/docker/daemon.json <<EOF
{
  "exec-opts": ["native.cgroupdriver=systemd"],
  "features":
  {
    "buildkit": true
  },
  "default-ulimits":
  {
    "nofile":
    {
      "Hard": 1048576,
      "Name": "nofile",
      "Soft": 1048576
    }
  },
  "log-driver": "json-file",
  "log-opts":
  {
    "max-size": "100m"
  },
  "storage-driver": "overlay2"
}
EOF


systemctl daemon-reload
systemctl enable containerd docker
systemctl restart containerd
systemctl restart docker

docker --version
containerd --version
docker info


cd "$BASE_DIRECTORY"

# The secrets are generated only once, the data in the DB depends on them
if [ ! -e .env ]; then
  # Keep the secrets out of the log
  { set +x; } 2> /dev/null
  PASSWORD=$(head -c 24 /dev/urandom | base64 | tr '+/' '-_')
  ENCRYPTION_KEY=$(head -c 32 /dev/urandom | base64)
  (
    umask 077
    sed -e "s|^POWERAUTH_TEST_SERVER_DATASOURCE_PASSWORD=.*|POWERAUTH_TEST_SERVER_DATASOURCE_PASSWORD=${PASSWORD}|" \
        -e "s|^POWERAUTH_SERVER_DB_MASTER_ENCRYPTION_KEY_AEAD_KMAC=.*|POWERAUTH_SERVER_DB_MASTER_ENCRYPTION_KEY_AEAD_KMAC=${ENCRYPTION_KEY}|" \
        .env.template > .env.new
  )
  mv .env.new .env
  set -x
fi

docker compose pull --quiet
docker compose up --detach --wait --wait-timeout 300
