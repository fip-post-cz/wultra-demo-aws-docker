#!/bin/bash

set -euxo pipefail
IFS=$'\n\t'

BASE_PATH=$(readlink --canonicalize "${BASH_SOURCE[0]}")
BASE_DIRECTORY="${BASE_PATH%/*}"

DATA_DIRECTORY="/data/data"
SSH_KEY_PATH="${DATA_DIRECTORY}/id_ed25519"
OUTPUTS="${DATA_DIRECTORY}/outputs.yaml"

if [ ! -e "$SSH_KEY_PATH" ]; then
  ssh-keygen -q -t ed25519 -N '' -C 'wultra-demo' -f "$SSH_KEY_PATH"
fi

SSH_PUBLIC_KEY=$(ssh-keygen -y -f "$SSH_KEY_PATH")

# Cloud-init downloads the release without a login, so check it before anything is created
function Setting()
{
  sed --quiet --regexp-extended "s/^$1 *= *\"([^\"]*)\".*/\1/p" "${BASE_DIRECTORY}/variables.tfvars"
}

RELEASE_URL="https://github.com/$(Setting github_repository)/releases/download/$(Setting release_version)/powerauth.tgz"
if ! curl --fail --head --location --silent --show-error --output /dev/null --max-time 30 "$RELEASE_URL"; then
  echo "Release ${RELEASE_URL} is not available. Push its git tag, wait for GitHub Actions and check that the repository is public." >&2
  exit 1
fi

terraform -chdir="${BASE_DIRECTORY}/terraform" init
terraform -chdir="${BASE_DIRECTORY}/terraform" apply -var-file="${BASE_DIRECTORY}/variables.tfvars" -var="ssh_public_key=${SSH_PUBLIC_KEY}" -state=${DATA_DIRECTORY}/terraform.state
terraform -chdir="${BASE_DIRECTORY}/terraform" output -state=${DATA_DIRECTORY}/terraform.state -json | jq 'with_entries(.value = .value.value)' | yq -P > "$OUTPUTS"

EC2_IP=$(yq -r '.instance.public_ip' "$OUTPUTS")

# The host key is new for every instance, so it is not verified or stored
SSH_OPTIONS=(
  -i "$SSH_KEY_PATH"
  -o BatchMode=yes
  -o ConnectTimeout=5
  -o IdentitiesOnly=yes
  -o LogLevel=ERROR
  -o ServerAliveInterval=15
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
)

# Wait until the instance is ready: SSH connects, cloud-init is done and "docker info" succeeds
function WaitForDockerReady()
{
  local INSTANCE_IP="$1"
  local READY_TIMEOUT=300
  local READY_INTERVAL=5
  local START ATTEMPT_START REMAINING EXIT_CODE OUTPUT ELAPSED PAUSE LEFT

  local CHECK='
    STATUS=$(cloud-init status 2>&1 | head -1)
    if [ "$STATUS" != "status: done" ]; then
      echo "$STATUS"
      [ "$STATUS" = "status: error" ] && exit 11
      exit 10
    fi
    sudo docker info
  '

  echo "Waiting for ${INSTANCE_IP}, at most ${READY_TIMEOUT} seconds"

  START=$SECONDS
  while true; do
    ATTEMPT_START=$SECONDS
    REMAINING=$((READY_TIMEOUT - (ATTEMPT_START - START)))

    if [ "$REMAINING" -le 0 ]; then
      echo "Instance ${INSTANCE_IP} is not ready after ${READY_TIMEOUT} seconds, see /var/log/cloud-init-output.log on the instance"
      return 1
    fi

    EXIT_CODE=0
    OUTPUT=$(timeout "$((REMAINING < 15 ? REMAINING : 15))" ssh -n "${SSH_OPTIONS[@]}" "admin@${INSTANCE_IP}" "$CHECK" 2>&1) || EXIT_CODE=$?

    ELAPSED=$((SECONDS - START))
    case "$EXIT_CODE" in
      0)
        echo "$OUTPUT"
        echo "[${ELAPSED}s] Ready: SSH connects, cloud-init is done and docker info works"
        return 0
        ;;
      10)  echo "[${ELAPSED}s] Not ready: SSH connects, cloud-init ${OUTPUT##*$'\n'}" ;;
      11)
        echo "[${ELAPSED}s] Cloud-init failed, see /var/log/cloud-init-output.log on the instance"
        return 1
        ;;
      124) echo "[${ELAPSED}s] Not ready: the attempt timed out" ;;
      255) echo "[${ELAPSED}s] Not ready: SSH does not connect: ${OUTPUT##*$'\n'}" ;;
      *)   echo "[${ELAPSED}s] Not ready: cloud-init is done, docker info fails: ${OUTPUT##*$'\n'}" ;;
    esac

    PAUSE=$((ATTEMPT_START + READY_INTERVAL - SECONDS))
    LEFT=$((START + READY_TIMEOUT - SECONDS))
    PAUSE=$((PAUSE < LEFT ? PAUSE : LEFT))
    if [ "$PAUSE" -gt 0 ]; then
      sleep "$PAUSE"
    fi
  done
}

# Check that the application is reachable from outside and print its addresses
function ShowApplication()
{
  local APP_URL="http://$1:8080/powerauth-test-server/"

  curl --fail --silent --show-error --output /dev/null --max-time 10 --retry 5 --retry-all-errors --retry-delay 3 "$APP_URL"

  local -
  { set +x; } 2> /dev/null
  echo
  echo "Úvodní stránka: ${APP_URL}"
  echo "Swagger, kde jde API zkoušet: ${APP_URL}swagger-ui/index.html"
}

WaitForDockerReady "$EC2_IP"
ShowApplication "$EC2_IP"
