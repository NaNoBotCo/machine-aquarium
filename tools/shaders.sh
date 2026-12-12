#!/bin/sh
# Rive compiles one .wgsl file at a time and has no include: each shader here starts with a shared head.
cd "$(dirname "$0")/shaders" || exit 1
mkdir -p ../../rive/shaders
for f in *.src; do
  { printf '// made by tools/shaders.sh from tools/shaders/%s\n' "$f"; sed -e '/^\/\/#common$/{r common.inc
d
}' "$f"; } > "../../rive/shaders/${f%.src}.wgsl"
done
