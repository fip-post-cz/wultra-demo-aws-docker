#!/bin/bash

set -euo pipefail

export PATH="${PATH}:/data/project"

exec "$@"
