#!/usr/bin/env bash
# Builds threadcred.apk from source.
# Requires: Android SDK (build-tools 35, platform android-35), Java 8-21, keytool, adb
#
# Usage:
#   ./build.sh                        # build only
#   ./build.sh install <device-serial> # build + install + launch
#   ./build.sh <TLV_HEX> <AGENT_ID_HEX> [device-serial]  # build with custom credentials

set -e

ANDROID_HOME="${ANDROID_HOME:-$HOME/Android/Sdk}"
BUILD_TOOLS="$ANDROID_HOME/build-tools/35.0.0"
PLATFORM="$ANDROID_HOME/platforms/android-35/android.jar"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$SCRIPT_DIR/out"
GMS_DIR="$OUT/gms"

TLV="${1:-0e080000000000010000000300000e4a0300001a35060004001fffe0020846bff3ed050d59130708fdc2e06ab81e337605104d55ba984e681bdf2f7299840f805ce7030b4553502d42522d34354630010270a40410fee0a60156acbef5577f455d545298480c0402a0f7f8}"
AGENT_ID="${2:-bd952cfcfd75d197e74448497aa7efd5}"
DEVICE_SERIAL="${3:-}"

echo "=== ThreadCred APK Builder ==="
echo "TLV: ${TLV:0:32}..."
echo "Border Agent ID: $AGENT_ID"

# Validate tools
for tool in javac keytool; do
    command -v "$tool" >/dev/null || { echo "ERROR: $tool not found"; exit 1; }
done
[ -f "$BUILD_TOOLS/d8" ] || { echo "ERROR: Android SDK build-tools 35 not found at $BUILD_TOOLS"; exit 1; }
[ -f "$PLATFORM" ] || { echo "ERROR: Android platform android-35 not found"; exit 1; }

mkdir -p "$OUT/classes" "$OUT/dex" "$GMS_DIR"

# Patch credentials into MainActivity
MAIN_SRC="$OUT/MainActivity.java"
sed "s|static final String TLV = \".*\";|static final String TLV = \"$TLV\";|" \
    "$SCRIPT_DIR/src/io/homeassistant/threadcred/MainActivity.java" \
  | sed "s|static final String BORDER_AGENT_ID = \".*\";|static final String BORDER_AGENT_ID = \"$AGENT_ID\";|" \
  > "$MAIN_SRC"

# Download GMS stubs if not cached
download_aar() {
    local url="$1" dest="$2" name="$3"
    if [ ! -f "$GMS_DIR/$name/classes.jar" ]; then
        echo "Downloading $name..."
        curl -fsSL "$url" -o "$GMS_DIR/$name.aar"
        mkdir -p "$GMS_DIR/$name"
        python3 -c "import zipfile; zipfile.ZipFile('$GMS_DIR/$name.aar').extract('classes.jar', '$GMS_DIR/$name/')"
    fi
}
download_aar "https://dl.google.com/android/maven2/com/google/android/gms/play-services-threadnetwork/16.0.0/play-services-threadnetwork-16.0.0.aar" "" "thread"
download_aar "https://dl.google.com/android/maven2/com/google/android/gms/play-services-basement/18.4.0/play-services-basement-18.4.0.aar" "" "basement"
download_aar "https://dl.google.com/android/maven2/com/google/android/gms/play-services-tasks/18.2.0/play-services-tasks-18.2.0.aar" "" "tasks"
download_aar "https://dl.google.com/android/maven2/com/google/android/gms/play-services-base/18.5.0/play-services-base-18.5.0.aar" "" "base"

GMS_CP="$GMS_DIR/thread/classes.jar:$GMS_DIR/basement/classes.jar:$GMS_DIR/tasks/classes.jar:$GMS_DIR/base/classes.jar"

# Collect all sources
find "$SCRIPT_DIR/src" -name "*.java" ! -path "*/threadcred/MainActivity.java" > "$OUT/sources.txt"
echo "$MAIN_SRC" >> "$OUT/sources.txt"

# Compile
echo "Compiling..."
rm -rf "$OUT/classes" && mkdir -p "$OUT/classes"
javac -source 8 -target 8 \
    -cp "$PLATFORM:$GMS_CP" \
    -d "$OUT/classes" \
    @"$OUT/sources.txt" 2>&1 | grep -v "warning:" || true

# DEX
echo "Converting to DEX..."
rm -rf "$OUT/dex" && mkdir -p "$OUT/dex"
"$BUILD_TOOLS/d8" \
    --lib "$PLATFORM" \
    --output "$OUT/dex/" \
    $(find "$OUT/classes" -name "*.class") \
    $GMS_DIR/thread/classes.jar \
    $GMS_DIR/basement/classes.jar \
    $GMS_DIR/tasks/classes.jar \
    $GMS_DIR/base/classes.jar 2>&1 | grep -v "^Warning" || true

# Package
echo "Packaging..."
"$BUILD_TOOLS/aapt2" link \
    -I "$PLATFORM" \
    --manifest "$SCRIPT_DIR/AndroidManifest.xml" \
    -o "$OUT/base.apk"

python3 -c "
import zipfile, shutil
shutil.copy('$OUT/base.apk', '$OUT/unsigned.apk')
with zipfile.ZipFile('$OUT/unsigned.apk', 'a') as z:
    z.write('$OUT/dex/classes.dex', 'classes.dex')
"

# Sign
KEYSTORE="$OUT/debug.keystore"
if [ ! -f "$KEYSTORE" ]; then
    keytool -genkeypair -v -keystore "$KEYSTORE" -alias debugkey \
        -keyalg RSA -keysize 2048 -validity 10000 \
        -storepass android -keypass android \
        -dname "CN=Debug,O=Android,C=US" 2>/dev/null
fi

"$BUILD_TOOLS/apksigner" sign \
    --ks "$KEYSTORE" --ks-key-alias debugkey \
    --ks-pass pass:android --key-pass pass:android \
    --out "$OUT/threadcred.apk" "$OUT/unsigned.apk" 2>&1 | grep -v WARNING

echo ""
echo "Built: $OUT/threadcred.apk"

# Install and launch if requested
if [ "${1:-}" = "install" ] || [ -n "$DEVICE_SERIAL" ]; then
    SERIAL_FLAG=""
    [ -n "$DEVICE_SERIAL" ] && SERIAL_FLAG="-s $DEVICE_SERIAL"
    echo "Installing..."
    adb $SERIAL_FLAG install -r "$OUT/threadcred.apk"
    echo "Launching — approve the system dialog on the phone..."
    adb $SERIAL_FLAG shell am start -n io.homeassistant.threadcred/.MainActivity
fi

echo "Done."
