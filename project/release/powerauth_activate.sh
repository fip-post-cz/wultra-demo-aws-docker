#!/bin/bash

# Creates an application in the PowerAuth server, configures it in the test server
# and creates an active activation for a user.
# Usage: powerauth_activate.sh [APPLICATION_ID] [USER_ID] [PIN]

set -euo pipefail

BASE_PATH=$(readlink --canonicalize "${BASH_SOURCE[0]}")
BASE_DIRECTORY="${BASE_PATH%/*}"

APPLICATION_ID="${1:-test-mobile-token}"
USER_ID="${2:-test-user}"
PIN="${3:-1234}"

SERVER_URL='http://server:8080/powerauth-java-server/rest/v4'
TEST_SERVER_URL='http://localhost:8080/powerauth-test-server'

# POST $2 to $1 from inside the app container, print the response, fail unless its status is OK
function Post()
{
  local RESPONSE
  RESPONSE=$(docker compose --project-directory "$BASE_DIRECTORY" exec -T app \
    curl --silent --show-error --max-time 60 --header 'Content-Type: application/json' --data "$2" "$1" < /dev/null)

  # The PowerAuth server returns formatted JSON, the test server compact
  RESPONSE=$(tr -d '\n' <<< "$RESPONSE" | sed -E 's/" *: */":/g')

  if [[ "$RESPONSE" != *'"status":"OK"'* ]]; then
    echo "POST $1 failed: ${RESPONSE}" >&2
    return 1
  fi
  echo "$RESPONSE"
}

# Print the first value of the JSON string field $2 in $1
function Field()
{
  local VALUE
  VALUE=$(grep --only-matching "\"$2\":\"[^\"]*\"" <<< "$1" | head -1 | cut -d'"' -f4)
  if [ -z "$VALUE" ]; then
    echo "Missing \"$2\" in the response" >&2
    return 1
  fi
  echo "$VALUE"
}

APPLICATIONS=$(Post "${SERVER_URL}/application/list" '{"requestObject":{}}')
if [[ "$APPLICATIONS" != *"\"${APPLICATION_ID}\""* ]]; then
  echo "Creating application ${APPLICATION_ID}"
  Post "${SERVER_URL}/application/create" "{\"requestObject\":{\"applicationId\":\"${APPLICATION_ID}\"}}" > /dev/null
fi

DETAIL=$(Post "${SERVER_URL}/application/detail" "{\"requestObject\":{\"applicationId\":\"${APPLICATION_ID}\"}}")
APPLICATION_KEY=$(Field "$DETAIL" applicationKey)
APPLICATION_SECRET=$(Field "$DETAIL" applicationSecret)
MOBILE_SDK_CONFIG=$(Field "$DETAIL" mobileSdkConfig)

echo "Configuring application ${APPLICATION_ID} in the test server"
Post "${TEST_SERVER_URL}/application/config" "{\"requestObject\":{\"applicationId\":\"${APPLICATION_ID}\",\"applicationName\":\"${APPLICATION_ID}\",\"applicationKey\":\"${APPLICATION_KEY}\",\"applicationSecret\":\"${APPLICATION_SECRET}\",\"mobileSdkConfig\":\"${MOBILE_SDK_CONFIG}\"}}" > /dev/null

echo "Creating activation for user ${USER_ID}"
INIT=$(Post "${SERVER_URL}/activation/init" "{\"requestObject\":{\"protocol\":\"powerauth\",\"userId\":\"${USER_ID}\",\"applicationId\":\"${APPLICATION_ID}\"}}")
ACTIVATION_CODE=$(Field "$INIT" activationCode)
CREATED=$(Post "${TEST_SERVER_URL}/activation/create" "{\"requestObject\":{\"applicationId\":\"${APPLICATION_ID}\",\"activationName\":\"${USER_ID}\",\"password\":\"${PIN}\",\"activationCode\":\"${ACTIVATION_CODE}\"}}")
ACTIVATION_ID=$(Field "$CREATED" activationId)
Post "${SERVER_URL}/activation/commit" "{\"requestObject\":{\"activationId\":\"${ACTIVATION_ID}\",\"externalUserId\":\"${USER_ID}\"}}" > /dev/null

STATUS=$(Post "${SERVER_URL}/activation/status" "{\"requestObject\":{\"activationId\":\"${ACTIVATION_ID}\"}}")
echo "Activation ${ACTIVATION_ID}: $(Field "$STATUS" activationStatus)"
