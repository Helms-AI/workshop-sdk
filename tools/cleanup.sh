#!/bin/bash
# Xcode can mount a read-only toolchain under a disposable home on hosted runners.
# Never traverse a mounted filesystem or detach an SDK managed by Xcode.
set -euo pipefail
root=$1
[[ "$root" =~ ^/private/tmp/workshop-(sdk|public)\.[a-zA-Z0-9]+$ ]] || exit 2
if mount | grep -F " on $root/" >/dev/null; then
  for item in "$root"/*; do
    if ! mount | grep -F " on $item" >/dev/null; then
      rm -rf -- "$item"
    fi
  done
  echo "Leaving the Xcode-managed mount for the runner to reclaim."
else
  rm -rf -- "$root"
fi
