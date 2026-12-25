import AppKit
import Foundation
import SwiftUI

struct ShelfItemTileView: View {
    let item: ShelfItem
    let isSelected: Bool
    let accentColor: Color
    let transferMode: ShelfTransferMode
    let dragItemsProvider: () -> [ShelfItem]
    let onDragEnded: ([URL], NSDragOperation) -> Void
    let onClick: (_ isCommandPressed: Bool, _ isShiftPressed: Bool) -> Void
    let onRemove: () -> Void

    @State private var isTileHovered = false
    @State private var isRemoveHovered = false
    @State private var iconImage: NSImage
    @State private var thumbnailImage: NSImage?

    private var showRemoveButton: Bool {
        isTileHovered || isRemoveHovered
    }

    init(
        item: ShelfItem,
        isSelected: Bool,
        accentColor: Color,
        transferMode: ShelfTransferMode,
        dragItemsProvider: @escaping () -> [ShelfItem],
        onDragEnded: @escaping ([URL], NSDragOperation) -> Void,
        onClick: @escaping (_ isCommandPressed: Bool, _ isShiftPressed: Bool) -> Void,
        onRemove: @escaping () -> Void
    ) {
        self.item = item
        self.isSelected = isSelected
        self.accentColor = accentColor
        self.transferMode = transferMode
        self.dragItemsProvider = dragItemsProvider
        self.onDragEnded = onDragEnded
        self.onClick = onClick
        self.onRemove = onRemove
        _iconImage = State(initialValue: item.icon())
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 5) {
                if let thumbnailImage {
                    Color.primary.opacity(0.08)
                        .frame(width: 66, height: 46)
                        .overlay {
                            Image(nsImage: thumbnailImage)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
                        )
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                } else {
                    Image(nsImage: iconImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 44, height: 44)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                }

                Text(item.fileName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(width: 82, height: 96)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? accentColor.opacity(0.28) : Color.primary.opacity(showRemoveButton ? 0.14 : 0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? accentColor : Color.primary.opacity(showRemoveButton ? 0.25 : 0.08), lineWidth: isSelected ? 1.5 : 0.75)
            )
            .overlay(
                ShelfDragInteractionOverlay(
                    item: item,
                    previewImage: thumbnailImage,
                    transferMode: transferMode,
                    dragItemsProvider: dragItemsProvider,
                    onDragEnded: onDragEnded,
                    onClick: onClick,
                    onHoverChanged: { hovering in
                        withAnimation(.easeInOut(duration: 0.12)) {
                            isTileHovered = hovering
                        }
                    }
                )
            )

            if showRemoveButton {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 0.75))
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.black.opacity(0.82),
                    hoverBackground: Color.red.opacity(0.85)
                ))
                .onHover { hovering in
                    isRemoveHovered = hovering
                }
                .help("Remove from Shelf")
                .padding(4)
                .transition(.scale(scale: 0.7).combined(with: .opacity))
            }
        }
        .help("\(item.fileName) — Click to select, Cmd/Shift+Click to multi-select, drag out to \(transferMode.displayName.lowercased())")
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isTileHovered = hovering
            }
        }
        .task(id: item.id) {
            guard item.isImage else { return }
            let url = item.url
            let loaded = await Task.detached(priority: .utility) {
                ShelfItem.loadThumbnail(for: url, maxPixelSize: 160)
            }.value
            if !Task.isCancelled, let loaded {
                withAnimation(.easeOut(duration: 0.15)) {
                    thumbnailImage = loaded
                }
            }
        }
    }
}

private struct ShelfDragInteractionOverlay: NSViewRepresentable {
    let item: ShelfItem
    let previewImage: NSImage?
    let transferMode: ShelfTransferMode
    let dragItemsProvider: () -> [ShelfItem]
    let onDragEnded: ([URL], NSDragOperation) -> Void
    let onClick: (_ isCommandPressed: Bool, _ isShiftPressed: Bool) -> Void
    let onHoverChanged: (Bool) -> Void

    func makeNSView(context: Context) -> ShelfDraggableNSView {
        let view = ShelfDraggableNSView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ nsView: ShelfDraggableNSView, context: Context) {
        nsView.item = item
        nsView.previewImage = previewImage
        nsView.transferMode = transferMode
        nsView.dragItemsProvider = dragItemsProvider
        nsView.onDragEnded = onDragEnded
        nsView.onClick = onClick
        nsView.onHoverChanged = onHoverChanged
    }
}

final class ShelfDraggableNSView: NSView, NSDraggingSource {
    var item: ShelfItem?
    var previewImage: NSImage?
    var transferMode: ShelfTransferMode = .copy
    var dragItemsProvider: (() -> [ShelfItem])?
    var onDragEnded: (([URL], NSDragOperation) -> Void)?
    var onClick: ((_ isCommandPressed: Bool, _ isShiftPressed: Bool) -> Void)?
    var onHoverChanged: ((Bool) -> Void)?

    private var trackingArea: NSTrackingArea?
    private var mouseDownLocation: NSPoint?
    private var mouseDownFlags: NSEvent.ModifierFlags = []
    private var didStartDrag = false
    private var currentDragURLs: [URL] = []

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(false)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        mouseDownLocation = convert(event.locationInWindow, from: nil)
        mouseDownFlags = event.modifierFlags.union(NSEvent.modifierFlags)
        didStartDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let start = mouseDownLocation else { return }
        let current = convert(event.locationInWindow, from: nil)
        let distance = hypot(current.x - start.x, current.y - start.y)
        guard distance >= 4 else { return }

        let itemsToDrag = dragItemsProvider?() ?? (item.map { [$0] } ?? [])
        guard !itemsToDrag.isEmpty else { return }

        currentDragURLs = itemsToDrag.map(\.url)
        let draggingItems: [NSDraggingItem] = itemsToDrag.compactMap { shelfItem in
            let draggingItem = NSDraggingItem(pasteboardWriter: shelfItem.url as NSURL)
            let isCurrentWithPreview = (shelfItem.id == item?.id && previewImage != nil)
            let icon = isCurrentWithPreview ? previewImage! : shelfItem.icon()
            let frame = isCurrentWithPreview
                ? NSRect(x: bounds.midX - 33, y: bounds.midY - 23, width: 66, height: 46)
                : NSRect(x: bounds.midX - 22, y: bounds.midY - 22, width: 44, height: 44)
            draggingItem.setDraggingFrame(frame, contents: icon)
            return draggingItem
        }

        didStartDrag = true
        beginDraggingSession(with: draggingItems, event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            mouseDownLocation = nil
            mouseDownFlags = []
            didStartDrag = false
        }
        guard !didStartDrag else { return }
        let combinedFlags = mouseDownFlags.union(event.modifierFlags).union(NSEvent.modifierFlags)
        let isCommandPressed = combinedFlags.contains(.command)
        let isShiftPressed = combinedFlags.contains(.shift)
        onClick?(isCommandPressed, isShiftPressed)
    }

    // MARK: - NSDraggingSource

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        switch transferMode {
        case .copy:
            return .copy
        case .move:
            return .move
        }
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        onDragEnded?(currentDragURLs, operation)
        currentDragURLs.removeAll()
    }
}
