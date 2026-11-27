#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  echo "Usage: $0 IMAGE" >&2
  exit 2
fi

container_id=$(docker run --detach --publish 127.0.0.1::8787 "$1")
# ShellCheck cannot resolve the EXIT trap on all versions.
# shellcheck disable=SC2329
cleanup() {
  local result=$?
  if (( result != 0 )); then
    docker logs --tail 80 "$container_id" >&2 || true
  fi
  docker rm --force --volumes "$container_id" >/dev/null
}
trap 'cleanup' EXIT

address=$(docker port "$container_id" 8787/tcp)
for ((attempt = 0; attempt < 90; attempt++)); do
  if curl --fail --silent --max-time 2 "http://$address/ping" | grep -q '"OK"'; then
    page=$(curl --fail --silent --show-error --location --max-time 10 "http://$address/")
    grep -Eq '<title>([^<]* - )?Readarr</title>' <<< "$page"
    echo "Readarr opened its database and served the web UI."
    exit 0
  fi
  if [[ $(docker inspect --format '{{.State.Running}}' "$container_id") != true ]]; then
    break
  fi
  sleep 1
done

echo "Readarr did not become ready." >&2
exit 1
