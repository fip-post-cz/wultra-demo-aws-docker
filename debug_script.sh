#!/bin/bash

docker compose -f docker-compose.yaml -f docker-compose.build.yaml run --rm wultra-demo wultra_apply.sh
