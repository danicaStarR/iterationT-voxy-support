#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
SHADERS_DIR="$PROJECT_DIR/shaders"
BUILD_DIR="$PROJECT_DIR/build"
OUTPUT="$BUILD_DIR/iterationT-voxy-support.zip"

if ! command -v zip >/dev/null 2>&1; then
	printf 'Error: zip is required to create the shader pack.\n' >&2
	exit 1
fi

if [[ ! -d "$SHADERS_DIR" ]]; then
	printf 'Error: shader directory not found: %s\n' "$SHADERS_DIR" >&2
	exit 1
fi

mkdir -p -- "$BUILD_DIR"
TEMP_DIR="$(mktemp -d "$BUILD_DIR/.pack.XXXXXX")"
trap 'rm -rf -- "$TEMP_DIR"' EXIT
TEMP_ZIP="$TEMP_DIR/iterationT-voxy-support.zip"

# A shader-pack archive must contain the shaders/ directory at its root.
(
	cd -- "$PROJECT_DIR"
	zip -q -r "$TEMP_ZIP" shaders
)

# Replace the previous archive only after the new one has been created.
mv -f -- "$TEMP_ZIP" "$OUTPUT"
printf 'Created %s\n' "$OUTPUT"
