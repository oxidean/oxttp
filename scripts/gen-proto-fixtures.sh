#!/bin/sh
# Regenerates core/proto/testdata/kitchen_sink.binpb from its .proto
# source (WI-0021 P1 — author-time protoc use per ADR-0021; the runtime
# never shells out to protoc, per ADR-0057). Requires protoc on PATH
# with the well-known types include tree (system or bundled).
set -eu
cd "$(dirname "$0")/.."
out=core/proto/testdata/kitchen_sink.binpb
src=core/proto/testdata/kitchen_sink.proto
inc=""
for cand in /usr/include /usr/local/include "$HOME/.local/include"; do
    if [ -f "$cand/google/protobuf/timestamp.proto" ]; then inc="$cand"; break; fi
done
if [ -z "$inc" ]; then
    echo "google/protobuf well-known types include dir not found" >&2
    exit 1
fi
protoc --descriptor_set_out="$out" --include_imports \
    -Icore/proto/testdata -I"$inc" "$(basename "$src")"
echo "wrote $out"
