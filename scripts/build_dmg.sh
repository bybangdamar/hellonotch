#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED_DATA="/tmp/HelloNotchRelease"
STAGING_DIR="/tmp/HelloNotchDMG"
RW_DMG="/tmp/HelloNotch-rw.dmg"
BG_DIR="${STAGING_DIR}/.background"
BG_PNG="${BG_DIR}/background.png"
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
echo "Verifying app code signature..."
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

echo "2/6 Preparing DMG staging folder and branded background..."
rm -rf "${STAGING_DIR}" "${RW_DMG}" "${OUTPUT_DMG}" "${OUTPUT_DMG}.sha256" "${OUTPUT_ZIP}" "${OUTPUT_ZIP}.sha256"
mkdir -p "${BG_DIR}"

cp -R "${APP_PATH}" "${STAGING_DIR}/Hello Notch.app"
ln -s /Applications "${STAGING_DIR}/Applications"

# Generate a clean 600x360 (1200x720 @2x) background image using native AppKit/CoreGraphics
swift - "${APP_ICON_SRC}" "${BG_PNG}" <<'SWIFT'
import AppKit
import Foundation

let args = CommandLine.arguments
let iconPath = args[1]
let outputPath = args[2]

let width: CGFloat = 600
let height: CGFloat = 360
let scale: CGFloat = 2

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(width * scale),
    pixelsHigh: Int(height * scale),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
rep.size = NSSize(width: width, height: height)

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx

// Clean light canvas
NSColor(calibratedWhite: 0.985, alpha: 1.0).setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()

// Subtle top-left brand icon + wordmark
if let icon = NSImage(contentsOfFile: iconPath) {
    let iconRect = NSRect(x: 34, y: height - 64, width: 32, height: 32)
    let clipPath = NSBezierPath(roundedRect: iconRect, xRadius: 7, yRadius: 7)
    NSGraphicsContext.saveGraphicsState()
    clipPath.addClip()
    icon.draw(in: iconRect)
    NSGraphicsContext.restoreGraphicsState()
}

let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 18, weight: .bold),
    .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1.0)
]
("Hello Notch" as NSString).draw(at: NSPoint(x: 74, y: height - 58), withAttributes: titleAttrs)

let subtitleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 12, weight: .medium),
    .foregroundColor: NSColor(calibratedWhite: 0.45, alpha: 1.0)
]
("Drag Hello Notch to Applications to install" as NSString).draw(at: NSPoint(x: 174, y: 34), withAttributes: subtitleAttrs)

// Clean center arrow from Hello Notch (165, 178) -> Applications (435, 178)
let arrowColor = NSColor(calibratedRed: 0.24, green: 0.46, blue: 0.95, alpha: 1.0)
arrowColor.setStroke()
let arrow = NSBezierPath()
arrow.lineWidth = 5.0
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 268, y: 178))
arrow.line(to: NSPoint(x: 330, y: 178))
arrow.move(to: NSPoint(x: 314, y: 194))
arrow.line(to: NSPoint(x: 332, y: 178))
arrow.line(to: NSPoint(x: 314, y: 162))
arrow.stroke()

NSGraphicsContext.restoreGraphicsState()

let pngData = rep.representation(using: .png, properties: [:])!
try pngData.write(to: URL(fileURLWithPath: outputPath))
SWIFT

echo "3/5 Creating writable DMG and styling Finder layout..."
hdiutil create \
  -volname "Hello Notch" \
  -srcfolder "${STAGING_DIR}" \
  -fs HFS+ \
  -format UDRW \
  -ov "${RW_DMG}"

MOUNT_POINT="/Volumes/Hello Notch"
hdiutil detach "${MOUNT_POINT}" -quiet 2>/dev/null || true
hdiutil attach "${RW_DMG}" -mountpoint "${MOUNT_POINT}" -nobrowse -readwrite

osascript <<'APPLESCRIPT'
tell application "Finder"
    tell disk "Hello Notch"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {240, 180, 840, 568}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:background.png"
        set position of item "Hello Notch.app" of container window to {165, 182}
        set position of item "Applications" of container window to {435, 182}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT

sync
hdiutil detach "${MOUNT_POINT}"

echo "4/5 Compressing final HelloNotch.dmg..."
hdiutil convert "${RW_DMG}" -format ULFO -o "${OUTPUT_DMG}"
rm -f "${RW_DMG}"

echo "5/5 Signing DMG and generating SHA-256 checksum..."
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
echo "  - ${OUTPUT_DMG} (SHA-256: $(cat "${OUTPUT_DMG}.sha256"))"
echo "  - ${OUTPUT_ZIP} (SHA-256: $(cat "${OUTPUT_ZIP}.sha256"))"

# Auto-run Sparkle sign_update if available in Xcode DerivedData
SIGN_UPDATE_BIN=$(ls -d "${HOME}/Library/Developer/Xcode/DerivedData"/HelloNotch-*/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update 2>/dev/null | head -n 1 || true)
if [[ -n "${SIGN_UPDATE_BIN}" ]]; then
  echo ""
  echo "Sparkle sign_update output:"
  "${SIGN_UPDATE_BIN}" "${OUTPUT_ZIP}"
fi

# Verify version strings are in sync across README.md, prd.md, and appcast.xml
SYNC_OK=1
if ! grep -q "version-${MARKETING_VERSION}-blue" "${PROJECT_DIR}/README.md"; then
  echo "WARNING: README.md version badge does not match ${MARKETING_VERSION}"
  SYNC_OK=0
fi
if ! grep -q "\`${MARKETING_VERSION}\` (build \`${BUILD_VERSION}\`)" "${PROJECT_DIR}/prd.md"; then
  echo "WARNING: prd.md header version does not match ${MARKETING_VERSION} (build ${BUILD_VERSION})"
  SYNC_OK=0
fi
if ! grep -q "<sparkle:shortVersionString>${MARKETING_VERSION}</sparkle:shortVersionString>" "${PROJECT_DIR}/appcast.xml" || ! grep -q "<sparkle:version>${BUILD_VERSION}</sparkle:version>" "${PROJECT_DIR}/appcast.xml"; then
  echo "WARNING: appcast.xml does not match ${MARKETING_VERSION} (build ${BUILD_VERSION})"
  SYNC_OK=0
fi
if [[ "${SYNC_OK}" -eq 1 ]]; then
  echo "Version sync check: OK (v${MARKETING_VERSION} build ${BUILD_VERSION} across Xcode, README.md, prd.md, appcast.xml)"
fi
