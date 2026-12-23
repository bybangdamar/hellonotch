import Foundation
import SwiftUI

struct DropzoneView: View {
    @ObservedObject var shelfStore: ShelfStore
    @ObservedObject var settings: AppSettings
    @ObservedObject var notchState: NotchState

    var body: some View {
        VStack(spacing: 8) {
            toolbar

            HStack(spacing: 10) {
                ShelfView(
                    store: shelfStore,
                    settings: settings,
                    notchState: notchState
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if settings.enableAirDrop {
                    AirDropView(
                        settings: settings,
                        notchState: notchState
                    )
                    .frame(width: settings.notchSize == .spacious ? 195 : 165)
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Picker("Transfer Mode", selection: Binding(
                get: { shelfStore.transferMode },
                set: { newValue in
                    guard newValue != shelfStore.transferMode else { return }
                    DispatchQueue.main.async {
                        shelfStore.setTransferMode(newValue)
                    }
                }
            )) {
                ForEach(ShelfTransferMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .help("Copy keeps items in Shelf; Move removes them after dragging out")

            if !shelfStore.selectedIDs.isEmpty {
                Text("\(shelfStore.selectedIDs.count) selected")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }

            Spacer()

            if !shelfStore.selectedIDs.isEmpty {
                Button {
                    shelfStore.clearSelection()
                } label: {
                    Text("Clear Selection")
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.white.opacity(0.10),
                    hoverBackground: Color.white.opacity(0.22),
                    normalForeground: .white.opacity(0.84),
                    hoverForeground: .white
                ))
                .help("Deselect all selected Shelf items")
            }

            Button {
                let count = shelfStore.items.count
                DispatchQueue.main.async {
                    NotchNativeAlert.confirm(
                        title: "Clear Dropzone Items?",
                        message: "Removes all \(count) staged item\(count == 1 ? "" : "s") from your Dropzone. Original files on your Mac will not be deleted.",
                        confirmTitle: "Clear All"
                    ) {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            shelfStore.clearAll()
                        }
                    }
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(shelfStore.items.isEmpty ? .white.opacity(0.28) : .white.opacity(0.84))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(HoverCircleIconButtonStyle(
                normalBackground: Color.white.opacity(shelfStore.items.isEmpty ? 0.04 : 0.10),
                hoverBackground: Color.red.opacity(0.65)
            ))
            .disabled(shelfStore.items.isEmpty)
            .help("Clear all staged references from Shelf")
        }
    }
}
