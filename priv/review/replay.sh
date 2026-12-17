#!/bin/sh
# Check just the verified export. Keep Lake's own sandbox enabled in both modes.
set -eu
file=$1
unset COMPARATOR_BWRAP LEAN_PATH LEAN_SRC_PATH
if [ -z "${PUDDING_CHECK_IMAGE:-}" ]; then
  lake --version
  sha256sum "$file"
  exec timeout 600 lake check --paranoid --from-export "$file"
fi
# Accept only a local image ID. Never resolve or pull a tag.
printf '%s\n' "$PUDDING_CHECK_IMAGE" | grep -Eq '^sha256:[0-9a-f]{64}$'
exec docker run --rm --pull never --user "$(id -u):$(id -g)" --network none --read-only --cap-drop ALL \
  --security-opt no-new-privileges --security-opt seccomp=unconfined \
  --security-opt label=disable --security-opt systempaths=unconfined \
  --pids-limit 256 --memory 6g --memory-swap 6g --cpus 2 \
  --ulimit nofile=1024:1024 --ulimit nproc=256:256 --ulimit core=0:0 \
  --tmpfs /scratch:rw,exec,nosuid,nodev,size=1g,mode=1777 \
  --tmpfs /tmp:rw,exec,nosuid,nodev,size=1g,mode=1777 \
  --mount "type=bind,src=$file,dst=/inputs/proof.ndjson,readonly" \
  --env LEAN_NUM_THREADS=2 "$PUDDING_CHECK_IMAGE" timeout 600 sh -ec '
    unset COMPARATOR_BWRAP LEAN_PATH LEAN_SRC_PATH
    mkdir -p "$HOME"
    lake --version
    sha256sum /inputs/proof.ndjson
    lake check --paranoid --from-export /inputs/proof.ndjson'
