#!/bin/bash

set -euxo pipefail
IFS=$'\n\t'

BASE_PATH=$(readlink --canonicalize "${BASH_SOURCE[0]}")
BASE_DIRECTORY="${BASE_PATH%/*}"

DATA_DIRECTORY="/data/data"
SSH_KEY_PATH="${DATA_DIRECTORY}/id_ed25519"

# The variable is required, but its value does not matter for destroy
SSH_PUBLIC_KEY=$(ssh-keygen -y -f "$SSH_KEY_PATH" || true)

terraform -chdir="${BASE_DIRECTORY}/terraform" init
terraform -chdir="${BASE_DIRECTORY}/terraform" destroy -var-file="${BASE_DIRECTORY}/variables.tfvars" -var="ssh_public_key=${SSH_PUBLIC_KEY}" -state=${DATA_DIRECTORY}/terraform.state
