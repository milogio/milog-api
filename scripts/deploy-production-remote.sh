#!/usr/bin/env bash
set -euo pipefail
umask 077

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

compose() {
    local env_file=$1
    shift
    docker compose --env-file "$env_file" -f docker-compose.production.yml "$@"
}

rollout() {
    compose "$1" up -d --no-deps --wait --wait-timeout 120 api nginx &&
        curl --fail --silent --show-error --max-time 10 -H 'Host: api.milog.ca' \
            http://127.0.0.1:8080/ready > /dev/null
}

cleanup() {
    local status=$?
    if [[ -f $candidate_env ]]; then
        if (( rollout_started )); then
            echo 'Deployment failed. Restoring the previously configured images.' >&2
            if rollout "$production_env"; then
                echo 'The previous release passed readiness.' >&2
            else
                echo 'Rollback failed. Inspect the API and Nginx services on the server.' >&2
            fi
        fi
        rm -f -- "$candidate_env"
    fi
    exit "$status"
}

deploy() {
    local php_image=$1 nginx_image=$2 resolved_images
    production_env=docker/production.env
    [[ -f $production_env && ! -L $production_env && -f docker-compose.production.yml ]] ||
        fail 'Expected a regular docker/production.env and docker-compose.production.yml in the production directory.'

    # Hold the lock across staging, rollout, and any rollback.
    exec 9< docker
    flock -n 9 || fail 'Another production deployment is running, or the deployment lock is unavailable.'
    unset MILOG_PHP_IMAGE MILOG_NGINX_IMAGE

    rollout_started=0
    candidate_env=$(mktemp "${production_env}.deploy.XXXXXX")
    trap cleanup EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 143' TERM

    if ! awk -v php="$php_image" -v nginx="$nginx_image" '
        /^MILOG_PHP_IMAGE=/ { $0 = "MILOG_PHP_IMAGE=" php; php_count++ }
        /^MILOG_NGINX_IMAGE=/ { $0 = "MILOG_NGINX_IMAGE=" nginx; nginx_count++ }
        { print }
        END { if (php_count != 1 || nginx_count != 1) exit 1 }
    ' "$production_env" > "$candidate_env"; then
        fail 'Could not stage the update. Expected exactly one KEY=value line for each image in docker/production.env.'
    fi
    chown --reference="$production_env" "$candidate_env"

    resolved_images=$(compose "$candidate_env" config --images api nginx) ||
        fail 'Could not resolve the staged production Compose configuration.'
    if ! grep -Fxq -- "$php_image" <<< "$resolved_images" || ! grep -Fxq -- "$nginx_image" <<< "$resolved_images"; then
        fail 'Compose did not resolve both requested image digests from the staged environment.'
    fi

    compose "$candidate_env" pull api nginx
    rollout_started=1
    rollout "$candidate_env" || fail 'The new release failed to start or pass readiness.'
    mv -f -- "$candidate_env" "$production_env"
    echo 'Deployed the PHP and Nginx images. Production readiness passed.'
}

deploy "$@"
