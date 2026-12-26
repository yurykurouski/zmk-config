#!/bin/bash
# Builds the dongle firmware in Docker and writes artifacts/sofle_dongle_rawhid.uf2.
#
# Why not ./local_build.sh: this repo's root is both the west workspace and a Zephyr module, and the
# module's zephyr/module.yml collides with the real zephyr/ checkout. CI is unaffected. Here the module
# files are copied to /tmp/mod inside the container and passed as -DZMK_EXTRA_MODULES instead.
#
# `west update` moves the tracked gitlinks under modules/ and zmk to the revisions the manifest wants.
# They are put back to the commits recorded in HEAD afterwards (ones whose objects are unavailable stay).
set -euo pipefail
cd "$(dirname "$0")/.."

docker info >/dev/null 2>&1 || { echo "Docker is not running" >&2; exit 1; }

status=0
docker run --rm -v "$(pwd):/workspace" -w /workspace zmkfirmware/zmk-build-arm:stable /bin/bash -c "
  set -e
  git config --global --add safe.directory '*'
  west update >/tmp/west_update.log 2>&1 || { echo 'west update failed:'; tail -10 /tmp/west_update.log; exit 1; }
  mkdir -p /tmp/mod/zephyr
  cp -r CMakeLists.txt boards dts src /tmp/mod/
  cp zephyr/module.yml /tmp/mod/zephyr/
  west zephyr-export >/dev/null
  west build -p -s zmk/app -b nice_nano//zmk -d /tmp/build_dongle -- \
    -DZMK_CONFIG=/workspace/config -DZMK_EXTRA_MODULES=/tmp/mod \
    '-DSHIELD=sofle_dongle dongle_display raw_hid_adapter' 2>&1 | tee /tmp/build_dongle.log | grep -E 'error|warning: .*(mac_info|hid_status)|FLASH:|RAM:|Wrote' || true
  grep -q '^Wrote' /tmp/build_dongle.log
  mkdir -p /workspace/artifacts
  cp /tmp/build_dongle/zephyr/zmk.uf2 /workspace/artifacts/sofle_dongle_rawhid.uf2
" || status=$?

for path in $(git status --short | awk '/^ M (modules|zmk)/{print $2}'); do
  sha=$(git ls-tree HEAD "$path" | awk '{print $3}')
  git -C "$path" checkout -q "$sha" 2>/dev/null || true
done

[ "$status" -eq 0 ] && echo "Built artifacts/sofle_dongle_rawhid.uf2"
exit $status
