#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED_DATA="/tmp/HelloNotchRelease"
STAGING_DIR="/tmp/HelloNotchDMG"
RW_DMG="/tmp/HelloNotch-rw.dmg"
BG_DIR="${STAGING_DIR}/.background"
BG_1X="${BG_DIR}/background1x.tiff"
BG_2X="${BG_DIR}/background2x.tiff"
BG_RAW_TIFF="${BG_DIR}/background-raw.tiff"
BG_TIFF="${BG_DIR}/background.tiff"
VOLUME_ICNS="/tmp/HelloNotchVolumeIcon.icns"
OUTPUT_DMG="${HOME}/Desktop/HelloNotch.dmg"
OUTPUT_ZIP="${HOME}/Desktop/HelloNotch.zip"
APP_ICON_SRC="${PROJECT_DIR}/HelloNotch/Assets.xcassets/AppIcon.appiconset/icon-128@2x.png"

echo "1/6 Building Hello Notch (Release Universal arm64 + x86_64, Hardened Runtime)..."
xcodebuild \
  -project "${PROJECT_DIR}/HelloNotch.xcodeproj" \
  -scheme HelloNotch \
  -configuration Release \
  -derivedDataPath "${DERIVED_DATA}" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  ENABLE_HARDENED_RUNTIME=YES \
  clean build

APP_PATH="${DERIVED_DATA}/Build/Products/Release/Hello Notch.app"
BINARY_PATH="${APP_PATH}/Contents/MacOS/Hello Notch"
echo "Verifying Universal binary architectures..."
lipo -info "${BINARY_PATH}"
ADAPTER_FRAMEWORK_BIN="${APP_PATH}/Contents/Frameworks/MediaRemoteAdapter.framework/MediaRemoteAdapter"
lipo -info "${ADAPTER_FRAMEWORK_BIN}"
echo "Verifying app code signature..."
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

echo "Verifying bundled Contents/Resources whitelist..."
RESOURCES_DIR="${APP_PATH}/Contents/Resources"
UNEXPECTED_RESOURCES=()
for entry in "${RESOURCES_DIR}"/*(N); do
  name="$(basename "${entry}")"
  case "${name}" in
    AppIcon.icns|Assets.car|default.metallib|mediaremote-adapter.pl|notif.mp3|indonesia_cities.json|*.lproj|*.strings|*.stringsdata)
      ;;
    *)
      UNEXPECTED_RESOURCES+=("${name}")
      ;;
  esac
done
if (( ${#UNEXPECTED_RESOURCES[@]} > 0 )); then
  echo "ERROR: Unexpected files found in Contents/Resources/: ${UNEXPECTED_RESOURCES[*]}" >&2
  echo "Move unused/source assets out of HelloNotch/ or update the whitelist in scripts/build_dmg.sh intentionally." >&2
  exit 1
fi
echo "Resources whitelist check: OK"

echo "2/6 Preparing DMG staging folder, volume icon, and HiDPI background..."
# Detach any existing mounted "Hello Notch" volume first to avoid "/Volumes/Hello Notch 1" collisions
for vol in "/Volumes/Hello Notch"*(N); do
  if [[ -d "${vol}" ]]; then
    hdiutil detach "${vol}" -force -quiet 2>/dev/null || true
  fi
done

rm -rf "${STAGING_DIR}" "${RW_DMG}" "${VOLUME_ICNS}" "${OUTPUT_DMG}" "${OUTPUT_DMG}.sha256" "${OUTPUT_ZIP}" "${OUTPUT_ZIP}.sha256"
mkdir -p "${BG_DIR}"

cp -R "${APP_PATH}" "${STAGING_DIR}/Hello Notch.app"
ln -s /Applications "${STAGING_DIR}/Applications"

# Build compact custom .VolumeIcon.icns with unique slices up to 512x512 (skipping duplicate 1024px slice)
ICON_SRC_DIR="${PROJECT_DIR}/HelloNotch/Assets.xcassets/AppIcon.appiconset"
python3 - "${ICON_SRC_DIR}" "${VOLUME_ICNS}" <<'PY'
import os, struct, sys

icon_dir, out_path = sys.argv[1], sys.argv[2]
entries = [
    (b"icp4", "icon-16.png"),
    (b"icp5", "icon-32.png"),
    (b"ic12", "icon-32@2x.png"),
    (b"ic07", "icon-128.png"),
    (b"ic08", "icon-256.png"),
    (b"ic09", "icon-256@2x.png"),
]
body = bytearray()
for ostype, filename in entries:
    png_data = open(os.path.join(icon_dir, filename), "rb").read()
    body.extend(ostype)
    body.extend(struct.pack(">I", 8 + len(png_data)))
    body.extend(png_data)

with open(out_path, "wb") as f:
    f.write(b"icns")
    f.write(struct.pack(">I", 8 + len(body)))
    f.write(body)
PY

# Generate both 1x (600x380) and 2x (1200x760) 24-bit opaque RGB LZW TIFFs, then combine into a multi-page HiDPI TIFF
swift - "${BG_1X}" "${BG_2X}" <<'SWIFT'
import AppKit
import Foundation

let out1x = CommandLine.arguments[1]
let out2x = CommandLine.arguments[2]

let width: CGFloat = 600
let height: CGFloat = 380

func renderBackground(scale: CGFloat, to outputPath: String) throws {
    let pxW = Int(width * scale)
    let pxH = Int(height * scale)

    // Render into 32-bit RGBA bitmap first because NSGraphicsContext does not support 24-bpp directly.
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: pxW * 4,
        bitsPerPixel: 32
    )!
    rep.size = NSSize(width: width, height: height)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx

    // Soft light-theme gradient (#F9FBFF -> #EEF3FA)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.980, green: 0.986, blue: 0.998, alpha: 1.0),
        NSColor(calibratedRed: 0.948, green: 0.962, blue: 0.986, alpha: 1.0),
        NSColor(calibratedRed: 0.918, green: 0.938, blue: 0.974, alpha: 1.0)
    ])!
    gradient.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

    // Subtle soft glow in the center
    if let glow = NSGradient(colors: [
        NSColor(calibratedRed: 0.30, green: 0.54, blue: 0.98, alpha: 0.07),
        NSColor(calibratedRed: 0.30, green: 0.54, blue: 0.98, alpha: 0.0)
    ]) {
        glow.draw(
            fromCenter: NSPoint(x: width / 2, y: 175),
            radius: 0,
            toCenter: NSPoint(x: width / 2, y: 175),
            radius: 250,
            options: []
        )
    }

    // Centered bold title ("Install Hello Notch")
    let titleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 23, weight: .bold),
        .foregroundColor: NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.18, alpha: 1.0)
    ]
    let titleStr = "Install Hello Notch" as NSString
    let titleSize = titleStr.size(withAttributes: titleAttrs)
    titleStr.draw(
        at: NSPoint(x: (width - titleSize.width) / 2, y: height - 74),
        withAttributes: titleAttrs
    )

    // Centered subtitle (drag-and-drop + double-click auto-install explanation)
    let subtitleAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13.0, weight: .regular),
        .foregroundColor: NSColor(calibratedRed: 0.40, green: 0.44, blue: 0.52, alpha: 1.0)
    ]
    let subtitleStr = "Drag Hello Notch onto Applications, or double-click to install" as NSString
    let subtitleSize = subtitleStr.size(withAttributes: subtitleAttrs)
    subtitleStr.draw(
        at: NSPoint(x: (width - subtitleSize.width) / 2, y: height - 98),
        withAttributes: subtitleAttrs
    )

    // Bold clean arrow centered between right app icon (x=430) and left Applications icon (x=170)
    // Finder icon center y_from_top = 210 -> CG y = height - 210 = 170
    let arrowY: CGFloat = height - 206
    let arrowColor = NSColor(calibratedRed: 0.16, green: 0.36, blue: 0.86, alpha: 1.0)
    arrowColor.setStroke()
    arrowColor.setFill()

    let shaft = NSBezierPath()
    shaft.lineWidth = 5.5
    shaft.lineCapStyle = .round
    shaft.move(to: NSPoint(x: 346, y: arrowY))
    shaft.line(to: NSPoint(x: 274, y: arrowY))
    shaft.stroke()

    let head = NSBezierPath()
    head.move(to: NSPoint(x: 252, y: arrowY))
    head.line(to: NSPoint(x: 278, y: arrowY + 12))
    head.line(to: NSPoint(x: 278, y: arrowY - 12))
    head.close()
    head.fill()

    ctx.cgContext.flush()
    NSGraphicsContext.restoreGraphicsState()

    // Strip unused alpha channel into a 24-bit opaque RGB bitmap for smaller TIFF size.
    let rgbRep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 3,
        hasAlpha: false,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: pxW * 3,
        bitsPerPixel: 24
    )!
    rgbRep.size = NSSize(width: width, height: height)

    if let src = rep.bitmapData, let dst = rgbRep.bitmapData {
        let pixelCount = pxW * pxH
        for i in 0..<pixelCount {
            dst[i * 3]     = src[i * 4]
            dst[i * 3 + 1] = src[i * 4 + 1]
            dst[i * 3 + 2] = src[i * 4 + 2]
        }
    }

    let tiffData = rgbRep.representation(
        using: .tiff,
        properties: [.compressionMethod: NSBitmapImageRep.TIFFCompression.lzw.rawValue]
    )!
    try tiffData.write(to: URL(fileURLWithPath: outputPath))
}

try renderBackground(scale: 1, to: out1x)
try renderBackground(scale: 2, to: out2x)
SWIFT

/usr/bin/tiffutil -cathidpicheck "${BG_1X}" "${BG_2X}" -out "${BG_RAW_TIFF}"
/usr/bin/tiffutil -lzw "${BG_RAW_TIFF}" -out "${BG_TIFF}"
rm -f "${BG_1X}" "${BG_2X}" "${BG_RAW_TIFF}"

echo "3/6 Creating writable DMG and styling Finder layout..."
hdiutil create \
  -volname "Hello Notch" \
  -srcfolder "${STAGING_DIR}" \
  -fs HFS+ \
  -format UDRW \
  -ov "${RW_DMG}"

MOUNT_POINT="/Volumes/Hello Notch"
# Mount WITHOUT -nobrowse so Finder indexes the disk and commits .DS_Store background & icon coordinates!
hdiutil attach "${RW_DMG}" -mountpoint "${MOUNT_POINT}" -readwrite -noverify -noautoopen

# Wait briefly after mounting so DiskArbitration & Finder register the writable volume
sleep 2

LAYOUT_COMMITTED=0
for attempt in 1 2 3; do
  osascript <<'APPLESCRIPT'
set volFolder to (POSIX file "/Volumes/Hello Notch") as alias
set bgAlias to (POSIX file "/Volumes/Hello Notch/.background/background.tiff") as alias
tell application "Finder"
    set w to make new Finder window to volFolder
    delay 1
    set current view of w to icon view
    try
        set pathbar visible of w to false
    end try
    try
        set statusbar visible of w to false
    end try
    try
        set toolbar visible of w to false
    end try
    try
        set sidebar width of w to 0
    end try
    set the bounds of w to {240, 180, 840, 588}
    set viewOptions to the icon view options of w
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 124
    set text size of viewOptions to 13
    set shows item info of viewOptions to false
    set background picture of viewOptions to bgAlias
    set position of item "Applications" of w to {170, 210}
    set position of item "Hello Notch.app" of w to {430, 210}
    delay 1.2
    close w
    delay 2
end tell
APPLESCRIPT

  # Verify .DS_Store persisted custom background, icon size, arrangement, icon coordinates, and clean window chrome before detaching
  if python3 - "${MOUNT_POINT}/.DS_Store" <<'PY'
import plistlib, sys
data = open(sys.argv[1], "rb").read()
icvp = None
bwsp = None
idx = 0
while True:
    i = data.find(b"bplist00", idx)
    if i == -1:
        break
    for end in range(i + 16, min(len(data) + 1, i + 4096)):
        try:
            obj = plistlib.loads(data[i:end])
            if isinstance(obj, dict):
                if "backgroundType" in obj:
                    icvp = obj
                elif "WindowBounds" in obj:
                    bwsp = obj
                break
        except Exception:
            pass
    idx = i + 8
iloc_count = data.count(b"Ilocblob")
chrome_ok = (
    bwsp is not None
    and bwsp.get("ShowToolbar") is False
    and bwsp.get("ShowStatusBar") is False
    and bwsp.get("ShowSidebar") is False
)
if (
    not icvp
    or not chrome_ok
    or icvp.get("backgroundType") != 2
    or icvp.get("arrangeBy") != "none"
    or icvp.get("iconSize") != 124.0
    or icvp.get("scrollPositionX", 0.0) != 0.0
    or icvp.get("scrollPositionY", 0.0) != 0.0
    or iloc_count < 2
):
    sys.exit(1)
print(f"Verified .DS_Store layout: backgroundType={icvp['backgroundType']}, iconSize={icvp['iconSize']}, arrangeBy={icvp['arrangeBy']}, Iloc={iloc_count}, scroll=({icvp.get('scrollPositionX')}, {icvp.get('scrollPositionY')}), chrome=clean")
PY
  then
    LAYOUT_COMMITTED=1
    break
  fi
  echo "Retrying Finder .DS_Store layout commit (attempt ${attempt}/3)..."
  sleep 1
done

if [[ "${LAYOUT_COMMITTED}" -ne 1 ]]; then
  echo "ERROR: Finder failed to commit custom DMG layout to .DS_Store after 3 attempts." >&2
  exit 1
fi

# Copy custom volume icon and hide helper files AFTER AppleScript finishes so Finder never resets .VolumeIcon.icns
cp "${VOLUME_ICNS}" "${MOUNT_POINT}/.VolumeIcon.icns"
rm -f "${VOLUME_ICNS}"
xcrun SetFile -c icnC "${MOUNT_POINT}/.VolumeIcon.icns"
xcrun SetFile -a V "${MOUNT_POINT}/.VolumeIcon.icns"
xcrun SetFile -a V "${MOUNT_POINT}/.background"
xcrun SetFile -a C "${MOUNT_POINT}"

# Ensure .DS_Store and volume attributes are flushed cleanly to disk before detaching
sleep 1
sync
hdiutil detach "${MOUNT_POINT}"

echo "4/6 Compressing final HelloNotch.dmg..."
hdiutil convert "${RW_DMG}" -format ULFO -o "${OUTPUT_DMG}"
rm -f "${RW_DMG}"

echo "5/6 Signing DMG and generating SHA-256 checksum..."
SIGN_ID=$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application|Apple Development/{print $2; exit}')
if [[ -n "${SIGN_ID}" ]]; then
  codesign --force --sign "${SIGN_ID}" --timestamp=none "${OUTPUT_DMG}"
  codesign --verify --verbose=2 "${OUTPUT_DMG}"
else
  echo "Warning: No codesigning identity found; DMG left unsigned."
fi

shasum -a 256 "${OUTPUT_DMG}" > "${OUTPUT_DMG}.sha256"

echo "6/6 Creating Sparkle-ready HelloNotch.zip and SHA-256 checksum..."
ditto -c -k --sequesterRsrc --keepParent "${APP_PATH}" "${OUTPUT_ZIP}"
shasum -a 256 "${OUTPUT_ZIP}" > "${OUTPUT_ZIP}.sha256"

# Extract active version/build from Xcode project and check release sync across docs & appcast.xml
MARKETING_VERSION=$(grep -m1 '"MARKETING_VERSION"' "${PROJECT_DIR}/HelloNotch.xcodeproj/project.xcproj" | sed -E 's/.*"MARKETING_VERSION":[[:space:]]*"([^"]+)".*/\1/')
BUILD_VERSION=$(grep -m1 '"CURRENT_PROJECT_VERSION"' "${PROJECT_DIR}/HelloNotch.xcodeproj/project.xcproj" | sed -E 's/.*"CURRENT_PROJECT_VERSION":[[:space:]]*"([^"]+)".*/\1/')

echo "Done! Created for v${MARKETING_VERSION} (build ${BUILD_VERSION}):"
DMG_BYTES=$(stat -f%z "${OUTPUT_DMG}")
ZIP_BYTES=$(stat -f%z "${OUTPUT_ZIP}")
DMG_MB=$(awk -v b="${DMG_BYTES}" 'BEGIN { printf "%.2f", b / 1000000 }')
ZIP_MB=$(awk -v b="${ZIP_BYTES}" 'BEGIN { printf "%.2f", b / 1000000 }')
echo "  - ${OUTPUT_DMG} (${DMG_MB} MB / ${DMG_BYTES} bytes, SHA-256: $(cat "${OUTPUT_DMG}.sha256"))"
echo "  - ${OUTPUT_ZIP} (${ZIP_MB} MB / ${ZIP_BYTES} bytes, SHA-256: $(cat "${OUTPUT_ZIP}.sha256"))"

DMG_BUDGET_BYTES=8500000
ZIP_BUDGET_BYTES=7500000
if (( DMG_BYTES > DMG_BUDGET_BYTES )); then
  echo "WARNING: HelloNotch.dmg (${DMG_MB} MB) exceeds the 8.50 MB size budget!" >&2
fi
if (( ZIP_BYTES > ZIP_BUDGET_BYTES )); then
  echo "WARNING: HelloNotch.zip (${ZIP_MB} MB) exceeds the 7.50 MB size budget!" >&2
fi

# Auto-run Sparkle sign_update if available in Xcode DerivedData
SIGN_UPDATE_BIN=""
for candidate in "${HOME}/Library/Developer/Xcode/DerivedData"/HelloNotch-*/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update(N); do
  SIGN_UPDATE_BIN="${candidate}"
  break
done
if [[ -n "${SIGN_UPDATE_BIN}" ]]; then
  echo ""
  echo "Sparkle sign_update output:"
  "${SIGN_UPDATE_BIN}" "${OUTPUT_ZIP}"
fi

# Verify version strings are in sync across README.md, PRD.md, and appcast.xml
SYNC_OK=1
if ! grep -q "version-${MARKETING_VERSION}-blue" "${PROJECT_DIR}/README.md"; then
  echo "WARNING: README.md version badge does not match ${MARKETING_VERSION}"
  SYNC_OK=0
fi
if ! grep -q "\`${MARKETING_VERSION}\` (build \`${BUILD_VERSION}\`)" "${PROJECT_DIR}/PRD.md"; then
  echo "WARNING: PRD.md header version does not match ${MARKETING_VERSION} (build ${BUILD_VERSION})"
  SYNC_OK=0
fi
if ! grep -q "<sparkle:shortVersionString>${MARKETING_VERSION}</sparkle:shortVersionString>" "${PROJECT_DIR}/appcast.xml" || ! grep -q "<sparkle:version>${BUILD_VERSION}</sparkle:version>" "${PROJECT_DIR}/appcast.xml"; then
  echo "WARNING: appcast.xml does not match ${MARKETING_VERSION} (build ${BUILD_VERSION})"
  SYNC_OK=0
fi
if [[ "${SYNC_OK}" -eq 1 ]]; then
  echo "Version sync check: OK (v${MARKETING_VERSION} build ${BUILD_VERSION} across Xcode, README.md, PRD.md, appcast.xml)"
fi
