#!/bin/bash
# =============================================================================
# build-multiarch.sh - build the web-app image for amd64 (Intel/AMD) AND arm64
# and combine them into ONE multi-arch manifest, so the same image name runs on
# either platform.
#
#   ./build-multiarch.sh                      # local manifest  localhost/ifmx-lab-console:latest
#   ./build-multiarch.sh --push REGISTRY/NAME:TAG   # also push the manifest
#
# Environment: IMAGE (default localhost/ifmx-lab-console:latest)
#              PLATFORMS (default "linux/amd64 linux/arm64")
# =============================================================================
set -e
cd "$(dirname "$0")"

IMAGE="${IMAGE:-localhost/ifmx-lab-console:latest}"
PLATFORMS="${PLATFORMS:-linux/amd64 linux/arm64}"

# Drop a previous image or manifest of the same name
podman manifest rm "$IMAGE" >/dev/null 2>&1 || podman rmi -f "$IMAGE" >/dev/null 2>&1 || true
podman manifest create "$IMAGE" >/dev/null

for p in $PLATFORMS; do
    echo ">> building $p"
    # --manifest adds each platform image to the manifest list
    podman build --platform "$p" --manifest "$IMAGE" ./web-app
done

echo ">> manifest $IMAGE:"
podman manifest inspect "$IMAGE" | grep -E '"architecture"|"os"' | tr -d ' \n' | sed 's/"os"/\n"os"/g'; echo

if [ "$1" = "--push" ] && [ -n "$2" ]; then
    echo ">> pushing manifest to $2"
    podman manifest push --all "$IMAGE" "docker://$2"
fi
