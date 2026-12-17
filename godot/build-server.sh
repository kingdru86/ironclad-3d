#!/bin/sh
# Keep current + previous successful Ironclad server image for rollback.
set -eu
cd "$(dirname "$0")"
image=ironclad-3d-server
export IRONCLAD_IMAGE_TAG=latest
previous=$(docker image inspect "$image:latest" --format '{{.Id}}' 2>/dev/null || true)
docker compose -f compose.yaml build arena
current=$(docker image inspect "$image:latest" --format '{{.Id}}')
# Never rotate away the last rollback on a no-op build or a failed build.
if [ -n "$previous" ] && [ "$previous" != "$current" ]; then
    docker image tag "$previous" "$image:rollback"
fi
rollback=$(docker image inspect "$image:rollback" --format '{{.Id}}' 2>/dev/null || true)
for candidate in $(docker image ls --no-trunc --quiet \
    --filter label=com.docker.compose.project=ironclad-3d \
    --filter label=com.docker.compose.service=arena | sort -u); do
    [ "$candidate" != "$current" ] || continue
    [ "$candidate" != "$rollback" ] || continue
    # Preserve images used by any container, including stopped deployments.
    [ -z "$(docker ps -a --quiet --filter "ancestor=$candidate")" ] || continue
    docker image rm "$candidate" || printf 'Retained referenced image %s\n' "$candidate" >&2
done
