#!/usr/bin/env bash
set -euo pipefail
VER=${1:-1.15.6}
mkdir -p ./bundletool
curl -fSL -o ./bundletool/bundletool-all-${VER}.jar \
  https://github.com/google/bundletool/releases/download/${VER}/bundletool-all-${VER}.jar
echo "Downloaded bundletool-all-${VER}.jar"













