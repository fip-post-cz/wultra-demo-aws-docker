#!/bin/bash

set -euxo pipefail

export PATH="${PATH}:/data/project"

exec "$@"
