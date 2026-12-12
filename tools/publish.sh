#!/bin/sh
# builds the shaders, signs the file with Rive (one of the plan's 50 publishes a month) and puts it beside the page
set -e
cd "$(dirname "$0")/.."
tools/shaders.sh
~/.rive/bin/rive rive --verify
~/.rive/bin/rive rive --publish
cp rive/build/sea.riv sea/sea.riv
ls -l sea/sea.riv
