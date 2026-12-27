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

echo "2/6 Preparing DMG staging folder, volume icon, and branded background..."
rm -rf "${STAGING_DIR}" "${RW_DMG}" "${OUTPUT_DMG}" "${OUTPUT_DMG}.sha256" "${OUTPUT_ZIP}" "${OUTPUT_ZIP}.sha256"
mkdir -p "${BG_DIR}"

cp -R "${APP_PATH}" "${STAGING_DIR}/Hello Notch.app"
ln -s /Applications "${STAGING_DIR}/Applications"

# Read active marketing version for the DMG header badge
MARKETING_VERSION_BADGE=$(grep -m1 '"MARKETING_VERSION"' "${PROJECT_DIR}/HelloNotch.xcodeproj/project.xcproj" | sed -E 's/.*"MARKETING_VERSION":[[:space:]]*"([^"]+)".*/\1/')

# Build custom .VolumeIcon.icns from AppIcon.appiconset using native iconutil
ICONSET_DIR="${STAGING_DIR}/.tmp_icon.iconset"
ICON_SRC_DIR="${PROJECT_DIR}/HelloNotch/Assets.xcassets/AppIcon.appiconset"
mkdir -p "${ICONSET_DIR}"
cp "${ICON_SRC_DIR}/icon-16.png"     "${ICONSET_DIR}/icon_16x16.png"
cp "${ICON_SRC_DIR}/icon-16@2x.png"  "${ICONSET_DIR}/icon_16x16@2x.png"
cp "${ICON_SRC_DIR}/icon-32.png"     "${ICONSET_DIR}/icon_32x32.png"
cp "${ICON_SRC_DIR}/icon-32@2x.png"  "${ICONSET_DIR}/icon_32x32@2x.png"
cp "${ICON_SRC_DIR}/icon-128.png"    "${ICONSET_DIR}/icon_128x128.png"
cp "${ICON_SRC_DIR}/icon-128@2x.png" "${ICONSET_DIR}/icon_128x128@2x.png"
cp "${ICON_SRC_DIR}/icon-256.png"    "${ICONSET_DIR}/icon_256x256.png"
cp "${ICON_SRC_DIR}/icon-256@2x.png" "${ICONSET_DIR}/icon_256x256@2x.png"
cp "${ICON_SRC_DIR}/icon-512.png"    "${ICONSET_DIR}/icon_512x512.png"
cp "${ICON_SRC_DIR}/icon-512@2x.png" "${ICONSET_DIR}/icon_512x512@2x.png"
iconutil -c icns "${ICONSET_DIR}" -o "${STAGING_DIR}/.VolumeIcon.icns"
rm -rf "${ICONSET_DIR}"

# Generate a clean 600x380 (1200x760 @2x) soft light-gradient background using native AppKit/CoreGraphics
swift - "${APP_ICON_SRC}" "${BG_PNG}" "${MARKETING_VERSION_BADGE}" <<'SWIFT'
import AppKit
import Foundation

let args = CommandLine.arguments
let iconPath = args[1]
let outputPath = args[2]
let versionText = "v\(args[3])"

let width: CGFloat = 600
let height: CGFloat = 380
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
let cg = ctx.cgContext

// Soft light theme gradient background (#FFFFFF -> #EEF2F8)
let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.992, green: 0.994, blue: 1.000, alpha: 1.0),
    NSColor(calibratedRed: 0.945, green: 0.960, blue: 0.985, alpha: 1.0),
    NSColor(calibratedRed: 0.915, green: 0.935, blue: 0.970, alpha: 1.0)
])!
gradient.draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

// Subtle radial highlight behind the icon zone
if let glow = NSGradient(colors: [
    NSColor(calibratedRed: 0.35, green: 0.58, blue: 1.0, alpha: 0.08),
    NSColor(calibratedRed: 0.35, green: 0.58, blue: 1.0, alpha: 0.0)
]) {
    glow.draw(
        fromCenter: NSPoint(x: width / 2, y: 205),
        radius: 0,
        toCenter: NSPoint(x: width / 2, y: 205),
        radius: 260,
        options: []
    )
}

// Centered top header lockup: icon + wordmark + version pill
let titleFont = NSFont.systemFont(ofSize: 20, weight: .bold)
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: titleFont,
    .foregroundColor: NSColor(calibratedRed: 0.10, green: 0.12, blue: 0.16, alpha: 1.0)
]
let titleStr = "Hello Notch" as NSString
let titleSize = titleStr.size(withAttributes: titleAttrs)

let badgeFont = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
let badgeAttrs: [NSAttributedString.Key: Any] = [
    .font: badgeFont,
    .foregroundColor: NSColor(calibratedRed: 0.24, green: 0.45, blue: 0.92, alpha: 1.0)
]
let badgeStr = versionText as NSString
let badgeSize = badgeStr.size(withAttributes: badgeAttrs)
let badgePadX: CGFloat = 8
let badgeWidth = badgeSize.width + badgePadX * 2
let badgeHeight: CGFloat = 20

let headerIconSize: CGFloat = 28
let headerSpacing: CGFloat = 9
let totalHeaderWidth = headerIconSize + headerSpacing + titleSize.width + 8 + badgeWidth
let headerStartX = (width - totalHeaderWidth) / 2
let headerCenterY: CGFloat = height - 56

if let icon = NSImage(contentsOfFile: iconPath) {
    let iconRect = NSRect(x: headerStartX, y: headerCenterY - headerIconSize / 2, width: headerIconSize, height: headerIconSize)
    let clipPath = NSBezierPath(roundedRect: iconRect, xRadius: 7, yRadius: 7)
    NSGraphicsContext.saveGraphicsState()
    clipPath.addClip()
    icon.draw(in: iconRect)
    NSGraphicsContext.restoreGraphicsState()
}

let titleX = headerStartX + headerIconSize + headerSpacing
titleStr.draw(at: NSPoint(x: titleX, y: headerCenterY - titleSize.height / 2), withAttributes: titleAttrs)

let badgeX = titleX + titleSize.width + 8
let badgeRect = NSRect(x: badgeX, y: headerCenterY - badgeHeight / 2, width: badgeWidth, height: badgeHeight)
let badgePath = NSBezierPath(roundedRect: badgeRect, xRadius: badgeHeight / 2, yRadius: badgeHeight / 2)
NSColor(calibratedRed: 0.24, green: 0.45, blue: 0.92, alpha: 0.11).setFill()
badgePath.fill()
badgeStr.draw(at: NSPoint(x: badgeX + badgePadX, y: headerCenterY - badgeSize.height / 2), withAttributes: badgeAttrs)

// Clean subtle rounded pill backdrop under icons for visual balance
let cardRect = NSRect(x: 78, y: 112, width: width - 156, height: 162)
let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 22, yRadius: 22)
NSColor.white.withAlphaComponent(0.55).setFill()
cardPath.fill()
NSColor(calibratedRed: 0.10, green: 0.15, blue: 0.25, alpha: 0.06).setStroke()
cardPath.lineWidth = 1
cardPath.stroke()

// Centered chevron arrow from Hello Notch (left) -> Applications (right)
let arrowColor = NSColor(calibratedRed: 0.24, green: 0.46, blue: 0.95, alpha: 0.90)
arrowColor.setStroke()
let arrowY: CGFloat = 198
let arrow = NSBezierPath()
arrow.lineWidth = 3.5
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 274, y: arrowY))
arrow.line(to: NSPoint(x: 322, y: arrowY))
arrow.move(to: NSPoint(x: 310, y: arrowY + 11))
arrow.line(to: NSPoint(x: 324, y: arrowY))
arrow.line(to: NSPoint(x: 310, y: arrowY - 11))
arrow.stroke()

// Bottom instructions (centered, crisp English copy)
let primaryAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
    .foregroundColor: NSColor(calibratedRed: 0.16, green: 0.19, blue: 0.25, alpha: 1.0)
]
let primaryStr = "Drag Hello Notch to Applications" as NSString
let primarySize = primaryStr.size(withAttributes: primaryAttrs)
primaryStr.draw(at: NSPoint(x: (width - primarySize.width) / 2, y: 58), withAttributes: primaryAttrs)

let secondaryAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 11.0, weight: .regular),
    .foregroundColor: NSColor(calibratedRed: 0.40, green: 0.45, blue: 0.53, alpha: 1.0)
]
let secondaryStr = "Or double-click Hello Notch to install automatically" as NSString
let secondarySize = secondaryStr.size(withAttributes: secondaryAttrs)
secondaryStr.draw(at: NSPoint(x: (width - secondarySize.width) / 2, y: 38), withAttributes: secondaryAttrs)

cg.flush()
NSGraphicsContext.restoreGraphicsState()

let pngData = rep.representation(using: .png, properties: [:])!
try pngData.write(to: URL(fileURLWithPath: outputPath))
SWIFT

echo "3/6 Creating writable DMG and styling Finder layout..."
hdiutil create \
  -volname "Hello Notch" \
  -srcfolder "${STAGING_DIR}" \
  -fs HFS+ \
  -format UDRW \
  -ov "${RW_DMG}"

MOUNT_POINT="/Volumes/Hello Notch"
hdiutil detach "${MOUNT_POINT}" -quiet 2>/dev/null || true
hdiutil attach "${RW_DMG}" -mountpoint "${MOUNT_POINT}" -nobrowse -readwrite

# Enable custom volume icon flag if SetFile is available
if command -v SetFile >/dev/null 2>&1; then
  SetFile -c icnC "${MOUNT_POINT}/.VolumeIcon.icns" || true
  SetFile -a C "${MOUNT_POINT}" || true
fi

# Hide internal helper files from Finder
if command -v SetFile >/dev/null 2>&1; then
  SetFile -a V "${MOUNT_POINT}/.background" || true
  SetFile -a V "${MOUNT_POINT}/.VolumeIcon.icns" || true
fi

osascript <<'APPLESCRIPT'
tell application "Finder"
    tell disk "Hello Notch"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set pathbar visible of container window to false
        set the bounds of container window to {240, 180, 840, 588}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 112
        set text size of viewOptions to 13
        set background picture of viewOptions to (POSIX file "/Volumes/Hello Notch/.background/background.png" as alias)
        set position of item "Hello Notch.app" of container window to {175, 198}
        set position of item "Applications" of container window to {425, 198}
        close
        open
        update without registering applications
        delay 2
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
