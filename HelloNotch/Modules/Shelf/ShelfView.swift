import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ShelfView: View {
    @ObservedObject var store: ShelfStore
    @ObservedObject var settings: AppSettings
    @ObservedObject var notchState: NotchState

    @State private var isDropTargeted = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(isDropTargeted ? 0.12 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? settings.accentColor.color : Color.primary.opacity(0.12),
                            style: StrokeStyle(lineWidth: isDropTargeted ? 1.5 : 1, dash: store.items.isEmpty ? [5, 4] : [])
                        )
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    store.clearSelectionFromBackgroundTap()
                }

            if store.items.isEmpty {
                emptyState
            } else {
                itemsTray
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: isDropTargeted ? "arrow.down.circle.fill" : "tray.and.arrow.down")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(isDropTargeted ? settings.accentColor.color : Color.primary.opacity(0.55))

            Text(isDropTargeted ? "Release to stage files" : "Drop files here to stage them")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.primary.opacity(0.82))

            Text("Only file references are kept in memory. Cmd+Click, Shift+Click, or Cmd+A to select.")
                .font(.system(size: 10))
                .foregroundStyle(.primary.opacity(0.48))
        }
        .padding(.horizontal, 12)
        .multilineTextAlignment(.center)
        .allowsHitTesting(false)
    }

    private var itemsTray: some View {
        let columns = [GridItem(.adaptive(minimum: 82), spacing: 10)]
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(store.items) { item in
                    ShelfItemTileView(
                        item: item,
                        isSelected: store.selectedIDs.contains(item.id),
                        accentColor: settings.accentColor.color,
                        transferMode: store.transferMode,
                        dragItemsProvider: {
                            store.dragItems(for: item.id)
                        },
                        onDragEnded: { urls, operation in
                            store.handleDragEnded(urls: urls, operation: operation)
                        },
                        onClick: { isCommandPressed, isShiftPressed in
                            store.handleClick(
                                id: item.id,
                                isCommandPressed: isCommandPressed,
                                isShiftPressed: isShiftPressed
                            )
                        },
                        onRemove: {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                store.remove(id: item.id)
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture {
                    store.clearSelectionFromBackgroundTap()
                }
        )
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        Task {
            var urls: [URL] = []
            for provider in fileProviders {
                if let url = await Self.loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            if !urls.isEmpty {
                store.add(urls: urls)
            }
        }
        return true
    }

    static func loadFileURL(from provider: NSItemProvider) async -> URL? {
        guard provider.canLoadObject(ofClass: URL.self) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                continuation.resume(returning: url?.isFileURL == true ? url : nil)
            }
        }
    }
}
