import AppKit
import Foundation
import SwiftUI

struct ClipboardView: View {
    @ObservedObject var store: ClipboardStore
    @ObservedObject var settings: AppSettings

    @State private var selectedFilter: ClipboardFilter = .all
    @State private var hasAppeared = false

    private var displayedItems: [ClipboardItem] {
        store.filteredItems(filter: selectedFilter)
    }

    var body: some View {
        VStack(spacing: 8) {
            toolbar

            if displayedItems.isEmpty {
                emptyState
            } else if settings.clipboardViewMode == .list {
                listView
            } else {
                gridView
            }
        }
        .onAppear {
            hasAppeared = false
            DispatchQueue.main.async {
                hasAppeared = true
            }
        }
        .onDisappear {
            hasAppeared = false
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Picker("Filter", selection: Binding(
                get: { selectedFilter },
                set: { newValue in
                    guard newValue != selectedFilter else { return }
                    DispatchQueue.main.async {
                        selectedFilter = newValue
                    }
                }
            )) {
                ForEach(ClipboardFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .help("Filter clipboard history")

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                ForEach(ClipboardViewMode.allCases) { mode in
                    let isSelected = settings.clipboardViewMode == mode
                    Button {
                        settings.clipboardViewMode = mode
                    } label: {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 10.5, weight: .medium))
                            .frame(width: 24, height: 20)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: isSelected ? Color.primary.opacity(0.20) : Color.clear,
                        hoverBackground: isSelected ? Color.primary.opacity(0.26) : Color.primary.opacity(0.12),
                        normalForeground: isSelected ? .primary : .primary.opacity(0.65),
                        hoverForeground: .primary
                    ))
                    .help("Switch to \(mode.displayName) view")
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.primary.opacity(0.08)))

            Button {
                let count = store.items.count
                DispatchQueue.main.async {
                    NotchNativeAlert.confirm(
                        title: "Clear Clipboard History?",
                        message: "Permanently removes all \(count) saved clipboard item\(count == 1 ? "" : "s"), including stored images. This action cannot be undone.",
                        confirmTitle: "Clear History"
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            store.clearHistory()
                        }
                    }
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(store.items.isEmpty ? Color.primary.opacity(0.28) : Color.primary.opacity(0.82))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: Color.primary.opacity(store.items.isEmpty ? 0.04 : 0.10),
                hoverBackground: Color.red.opacity(0.65)
            ))
            .disabled(store.items.isEmpty)
            .help("Clear all saved clipboard items")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 5) {
            Image(systemName: "doc.on.clipboard")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(.primary.opacity(0.45))
            Text(store.items.isEmpty ? "Clipboard history is empty" : "No items match this filter")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.72))
            Text("Sensitive password entries are automatically ignored.")
                .font(.system(size: 10))
                .foregroundStyle(.primary.opacity(0.4))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var listView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 5) {
                ForEach(Array(displayedItems.enumerated()), id: \.element.id) { index, item in
                    ClipboardRowView(
                        item: item,
                        thumbnail: item.category == .image ? store.thumbnailImage(for: item) : nil,
                        isCopied: store.copiedItemID == item.id,
                        ocrEnabled: settings.clipboardOCREnabled && item.category == .image,
                        isOCRProcessing: store.ocrProcessingItemID == item.id,
                        ocrFeedback: store.ocrFeedbackItemID == item.id ? store.ocrFeedbackMessage : nil,
                        accentColor: settings.accentColor.color,
                        onCopy: { store.copyToPasteboard(item) },
                        onExtractText: { store.extractTextFromImage(item) },
                        onTogglePin: { store.togglePin(id: item.id) },
                        onRemove: { store.remove(id: item.id) }
                    )
                    .opacity(hasAppeared ? 1 : 0)
                    .blur(radius: hasAppeared ? 0 : 6)
                    .animation(
                        .easeOut(duration: 0.22).delay(Double(min(index, 12)) * 0.03),
                        value: hasAppeared
                    )
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var gridView: some View {
        let columns = [GridItem(.adaptive(minimum: 112), spacing: 8)]
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Array(displayedItems.enumerated()), id: \.element.id) { index, item in
                    ClipboardGridCardView(
                        item: item,
                        thumbnail: item.category == .image ? store.thumbnailImage(for: item) : nil,
                        isCopied: store.copiedItemID == item.id,
                        ocrEnabled: settings.clipboardOCREnabled && item.category == .image,
                        isOCRProcessing: store.ocrProcessingItemID == item.id,
                        ocrFeedback: store.ocrFeedbackItemID == item.id ? store.ocrFeedbackMessage : nil,
                        accentColor: settings.accentColor.color,
                        onCopy: { store.copyToPasteboard(item) },
                        onExtractText: { store.extractTextFromImage(item) },
                        onTogglePin: { store.togglePin(id: item.id) },
                        onRemove: { store.remove(id: item.id) }
                    )
                    .opacity(hasAppeared ? 1 : 0)
                    .blur(radius: hasAppeared ? 0 : 6)
                    .animation(
                        .easeOut(duration: 0.22).delay(Double(min(index, 12)) * 0.03),
                        value: hasAppeared
                    )
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct ClipboardRowView: View {
    let item: ClipboardItem
    let thumbnail: NSImage?
    let isCopied: Bool
    let ocrEnabled: Bool
    let isOCRProcessing: Bool
    let ocrFeedback: String?
    let accentColor: Color
    let onCopy: () -> Void
    let onExtractText: () -> Void
    let onTogglePin: () -> Void
    let onRemove: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            leadingIcon

            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayText)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(item.secondaryText)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.primary.opacity(0.45))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if isOCRProcessing {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 18, height: 18)
            } else if let ocrFeedback, !ocrFeedback.isEmpty {
                let isSuccess = ocrFeedback == "Text copied" || ocrFeedback == "Code copied"
                Text(ocrFeedback)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(isSuccess ? Color.green : Color.primary.opacity(0.75))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill((isSuccess ? Color.green : Color.primary).opacity(0.18)))
            } else if isCopied {
                Text("Copied")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(accentColor))
            } else if isHovered || item.isPinned {
                HStack(spacing: 4) {
                    if ocrEnabled && isHovered {
                        Button(action: onExtractText) {
                            Text("OCR")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.92))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: Color.primary.opacity(0.12),
                            hoverBackground: accentColor.opacity(0.85),
                            normalForeground: .primary.opacity(0.92),
                            hoverForeground: .white
                        ))
                        .help("Extract and copy text from image using Vision OCR")
                    }

                    if isHovered || item.isPinned {
                        Button(action: onTogglePin) {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 10))
                                .foregroundStyle(item.isPinned ? accentColor : Color.primary.opacity(0.72))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(HoverCircleIconButtonStyle())
                        .help(item.isPinned ? "Unpin item" : "Pin item")
                    }

                    if isHovered {
                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.8))
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(HoverCircleIconButtonStyle(
                            normalBackground: Color.primary.opacity(0.08),
                            hoverBackground: Color.red.opacity(0.65)
                        ))
                        .help("Remove item")
                    }
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isCopied ? accentColor.opacity(0.22) : Color.primary.opacity(isHovered ? 0.11 : 0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isCopied ? accentColor : Color.primary.opacity(0.08), lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onCopy)
        .onHover { isHovered = $0 }
        .help("Click to copy")
    }

    @ViewBuilder
    private var leadingIcon: some View {
        if let thumbnail {
            Color.primary.opacity(0.08)
                .frame(width: 28, height: 28)
                .overlay {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                }
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            Image(systemName: item.category.systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.78))
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08)))
        }
    }
}

private struct ClipboardGridCardView: View {
    let item: ClipboardItem
    let thumbnail: NSImage?
    let isCopied: Bool
    let ocrEnabled: Bool
    let isOCRProcessing: Bool
    let ocrFeedback: String?
    let accentColor: Color
    let onCopy: () -> Void
    let onExtractText: () -> Void
    let onTogglePin: () -> Void
    let onRemove: () -> Void

    @State private var isHovered = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 5) {
                if let thumbnail {
                    Color.primary.opacity(0.08)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .overlay {
                            Image(nsImage: thumbnail)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else {
                    Text(item.displayText)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.9))
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, minHeight: 42, alignment: .topLeading)
                }

                HStack(spacing: 4) {
                    Image(systemName: item.category.systemImage)
                        .font(.system(size: 9))
                        .foregroundStyle(.primary.opacity(0.5))
                    if isOCRProcessing {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let ocrFeedback, !ocrFeedback.isEmpty {
                        Text(ocrFeedback)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(ocrFeedback == "Text copied" ? Color.green : Color.primary.opacity(0.65))
                            .lineLimit(1)
                    } else {
                        Text(isCopied ? "Copied" : item.secondaryText)
                            .font(.system(size: 9.5, weight: isCopied ? .semibold : .regular))
                            .foregroundStyle(isCopied ? accentColor : Color.primary.opacity(0.5))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    if ocrEnabled && !isOCRProcessing && ocrFeedback == nil {
                        Button(action: onExtractText) {
                            Text("OCR")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.primary.opacity(0.92))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                        }
                        .buttonStyle(HoverCapsuleButtonStyle(
                            normalBackground: Color.primary.opacity(0.12),
                            hoverBackground: accentColor.opacity(0.85),
                            normalForeground: .primary.opacity(0.92),
                            hoverForeground: .white
                        ))
                        .help("Extract and copy text from image using Vision OCR")
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isCopied ? accentColor.opacity(0.22) : Color.primary.opacity(isHovered ? 0.12 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isCopied ? accentColor : Color.primary.opacity(0.08), lineWidth: 0.75)
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: onCopy)

            if isHovered || item.isPinned {
                HStack(spacing: 3) {
                    Button(action: onTogglePin) {
                        Image(systemName: item.isPinned ? "pin.fill" : "pin")
                            .font(.system(size: 8.5))
                            .foregroundStyle(item.isPinned ? accentColor : .white)
                            .frame(width: 17, height: 17)
                    }
                    .buttonStyle(HoverCircleIconButtonStyle(
                        normalBackground: Color.black.opacity(0.75),
                        hoverBackground: Color.black.opacity(0.90)
                    ))
                    .help(item.isPinned ? "Unpin item" : "Pin item")

                    if isHovered {
                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 17, height: 17)
                        }
                        .buttonStyle(HoverCircleIconButtonStyle(
                            normalBackground: Color.black.opacity(0.75),
                            hoverBackground: Color.red.opacity(0.85)
                        ))
                        .help("Remove item")
                    }
                }
                .padding(5)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onHover { isHovered = $0 }
        .help("Click to copy")
    }
}
