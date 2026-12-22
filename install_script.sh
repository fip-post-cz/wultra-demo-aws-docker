#!/bin/bash

set -euxo pipefail
IFS=$'\n\t'

BASE_PATH=$(readlink --canonicalize "${BASH_SOURCE:-$0}")
BASE_DIRECTORY="${BASE_PATH%/*}"

export DEBIAN_FRONTEND="noninteractive"

apt-get update --assume-yes
apt-get dist-upgrade --assume-yes
apt-get install --assume-yes --no-install-recommends apt-transport-https ca-certificates curl gnupg jq lsb-release openssh-client tar unzip


function InstallAWSCli()
{
    local TEMPORARY_FILE=$(mktemp)
    local TEMPORARY_DIRECTORY=$(mktemp --directory)

    curl --silent --insecure --location --fail --output "$TEMPORARY_FILE" --url "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip"
    unzip -q -d "$TEMPORARY_DIRECTORY" "$TEMPORARY_FILE"

    pushd "$TEMPORARY_DIRECTORY" &> /dev/null
    ./aws/install --update
    popd &> /dev/null

    aws --version
}

function InstallJq()
{
    local REPOSITORY_SLUG='mikefarah/yq'
    local OS='linux'
    local ARCHITECTURE='amd64'
    local SUFFIX='.tar.gz'
    local SOURCE_FILE_NAME='./yq_linux_amd64'
    local TARGET_FILE_PATH='/usr/local/bin/yq'

    local DOWNLOAD_URL=$(curl --silent --location --fail "https://api.github.com/repos/${REPOSITORY_SLUG}/releases/latest" | jq -r '.assets[].browser_download_url' | sed --silent --regexp-extended 's/^(.*'"$OS"'.*'"$ARCHITECTURE"'.*'"$SUFFIX"')$/\1/p')

    local TEMPORARY_FILE=$(mktemp)
    local TEMPORARY_DIRECTORY=$(mktemp --directory)

    curl  --fail --location --show-error --silent --remote-time --output "$TEMPORARY_FILE" --url "$DOWNLOAD_URL"
    tar xf "$TEMPORARY_FILE" -C "$TEMPORARY_DIRECTORY"

    install --owner=root --group=root --mode=0755 --preserve-timestamps "${TEMPORARY_DIRECTORY}/${SOURCE_FILE_NAME}" "$TARGET_FILE_PATH"

    yq --version
}

function InstallTerraform()
{
    curl --location --fail --silent --show-error 'https://apt.releases.hashicorp.com/gpg' | gpg --dearmor --yes --output '/etc/apt/keyrings/hashicorp-archive-keyring.gpg'

    echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com trixie main" > /etc/apt/sources.list.d/hashicorp.list

    apt-get update --assume-yes
    apt-get install --assume-yes --no-install-recommends terraform
}

InstallAWSCli
InstallJq
InstallTerraform

rm --recursive --force /var/cache/apt/*.bin /var/cache/apt/archives/*.deb /var/cache/apt/archives/partial/* /var/lib/apt/lists/* /tmp/* 2>/dev/null || true
