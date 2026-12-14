#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo 'Usage: scripts/deploy-production.sh SSH_USER MILOG_PHP_IMAGE=<digest-ref> MILOG_NGINX_IMAGE=<digest-ref>'
    echo 'Copy both assignments from the same successful Publish API images run.'
}

if [[ $# == 1 && $1 == --help ]]; then
    usage
    exit 0
fi
if [[ $# != 3 ]]; then
    usage >&2
    exit 2
fi

ssh_user=$1
if [[ ! $ssh_user =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]]; then
    echo 'Enter the SSH username for api.milog.ca.' >&2
    exit 2
fi
if [[ ! $2 =~ ^MILOG_PHP_IMAGE=ghcr\.io/milogio/milog-api-php@sha256:[0-9a-f]{64}$ ||
      ! $3 =~ ^MILOG_NGINX_IMAGE=ghcr\.io/milogio/milog-api-nginx@sha256:[0-9a-f]{64}$ ]]; then
    usage >&2
    exit 2
fi

ssh_key=$HOME/.ssh/milog-prod-admin-2026
if [[ ! -r $ssh_key ]]; then
    printf 'Cannot read the deployment SSH key at %s\n' "$ssh_key" >&2
    exit 1
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
php_image=${2#MILOG_PHP_IMAGE=}
nginx_image=${3#MILOG_NGINX_IMAGE=}

exec ssh -T -i "$ssh_key" -l "$ssh_user" \
    -o IdentitiesOnly=yes -o PreferredAuthentications=publickey -o StrictHostKeyChecking=ask \
    api.milog.ca "cd /opt/milog-api && exec sudo -n bash -s -- '$php_image' '$nginx_image'" \
    < "$script_dir/deploy-production-remote.sh"
