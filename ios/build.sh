#!/usr/bin/env bash
# Builds libBarcodeScannerANE.a and copies it next to this script or under ./build/.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$SCRIPT_DIR/BarcodeScannerANE.xcodeproj"
SCHEME="BarcodeScannerANE"
CONFIGURATION="${CONFIGURATION:-Release}"
SDK="${SDK:-iphoneos}"
OUT_MODE="build"

usage() {
  cat <<'EOF'
Usage: build.sh [options]

  Builds the static library and copies libBarcodeScannerANE.a to a chosen folder.

Options:
  --out build     Copy to ios/build/libBarcodeScannerANE.a (default)
  --out same      Copy to ios/libBarcodeScannerANE.a (same folder as the .xcodeproj)
  -c, --configuration Release        (Release only; Debug was removed from the project)
  --sdk iphoneos|iphonesimulator      (default: iphoneos, or SDK env)

Environment:
  CONFIGURATION   Same as -c
  SDK             Same as --sdk

Examples:
  ./build.sh
  ./build.sh --out same
  ./build.sh --out build --sdk iphonesimulator
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --out)
      OUT_MODE="${2:-}"
      shift 2
      ;;
    -c|--configuration)
      CONFIGURATION="${2:-}"
      shift 2
      ;;
    --sdk)
      SDK="${2:-}"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ "$CONFIGURATION" != "Release" ]]; then
  echo "build.sh: project is Release-only; using Release instead of «${CONFIGURATION}»." >&2
  CONFIGURATION="Release"
fi

case "$OUT_MODE" in
  build|same) ;;
  *)
    echo "Invalid --out: use 'build' or 'same'" >&2
    exit 1
    ;;
esac

if [[ "$SDK" == "iphonesimulator" ]]; then
  DESTINATION='generic/platform=iOS Simulator'
else
  DESTINATION='generic/platform=iOS'
fi

DERIVED_DATA="$SCRIPT_DIR/build/DerivedData"
mkdir -p "$DERIVED_DATA"

echo "Building $SCHEME ($CONFIGURATION, $SDK)…"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -sdk "$SDK" \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED_DATA" \
  build \
  CODE_SIGNING_ALLOWED=NO

# Product path matches CONFIGURATION and SDK platform folder name.
PRODUCT_SUBDIR="${CONFIGURATION}-${SDK}"
BUILT_A="$DERIVED_DATA/Build/Products/$PRODUCT_SUBDIR/libBarcodeScannerANE.a"

if [[ ! -f "$BUILT_A" ]]; then
  echo "Expected product not found: $BUILT_A" >&2
  exit 1
fi

case "$OUT_MODE" in
  build)
    DEST_DIR="$SCRIPT_DIR/build"
    ;;
  same)
    DEST_DIR="$SCRIPT_DIR"
    ;;
esac

mkdir -p "$DEST_DIR"
DEST="$DEST_DIR/libBarcodeScannerANE.a"
cp -f "$BUILT_A" "$DEST"
echo "Copied: $DEST"
