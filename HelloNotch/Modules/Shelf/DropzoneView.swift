import Foundation
import SwiftUI

struct DropzoneView: View {
    @ObservedObject var shelfStore: ShelfStore
    @ObservedObject var localReceiveStore: LocalReceiveStore
    @ObservedObject var settings: AppSettings
    @ObservedObject var notchState: NotchState

    private let activeGreen = Color(red: 0.20, green: 0.78, blue: 0.48)

    var body: some View {
        VStack(spacing: 8) {
            toolbar

            if localReceiveStore.isReceivePanelPresented {
                LocalReceiveView(
                    store: localReceiveStore,
                    settings: settings
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
            } else {
                VStack(spacing: 8) {
                    if let arrival = localReceiveStore.arrivalToastFile {
                        LocalReceiveArrivalBanner(
                            item: arrival,
                            onReveal: { localReceiveStore.revealFile(arrival) },
                            onDismiss: { localReceiveStore.dismissArrivalToast() }
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }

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
                            .frame(width: 165)
                            .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .animation(.easeOut(duration: 0.18), value: localReceiveStore.arrivalToastFile?.id)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.16), value: localReceiveStore.isReceivePanelPresented)
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            if localReceiveStore.isReceivePanelPresented {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        localReceiveStore.isReceivePanelPresented = false
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Shelf")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                }
                .buttonStyle(HoverCapsuleButtonStyle(
                    normalBackground: Color.primary.opacity(0.08),
                    hoverBackground: Color.primary.opacity(0.16),
                    normalForeground: .primary.opacity(0.84),
                    hoverForeground: .primary
                ))
                .help("Back to Shelf & AirDrop")

                Text("Scan to Send")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.9))

                Spacer()

                if localReceiveStore.isSessionActive {
                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(activeGreen)
                                .frame(width: 6, height: 6)
                            Text(receiveStatusText(at: context.date))
                                .font(.system(size: 10.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(activeGreen)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(activeGreen.opacity(0.12))
                        )
                    }

                    Button {
                        localReceiveStore.stopSession()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 8.5, weight: .bold))
                            Text("Stop")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.red.opacity(0.14),
                        hoverBackground: Color.red.opacity(0.85),
                        normalForeground: Color(red: 0.96, green: 0.42, blue: 0.38),
                        hoverForeground: .white
                    ))
                    .help("Stop Receive session and invalidate QR code immediately")
                }
            } else {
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
                        .foregroundStyle(.primary.opacity(0.65))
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
                        normalBackground: Color.primary.opacity(0.10),
                        hoverBackground: Color.primary.opacity(0.22),
                        normalForeground: .primary.opacity(0.84),
                        hoverForeground: .primary
                    ))
                    .help("Deselect all selected Shelf items")
                }

                if let feedback = shelfStore.zipFeedback {
                    Text(feedback)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(feedback == "Zipped!" ? .green : .red)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill((feedback == "Zipped!" ? Color.green : Color.red).opacity(0.16)))
                }

                if !shelfStore.items.isEmpty {
                    Button {
                        shelfStore.zipCurrentItems()
                    } label: {
                        HStack(spacing: 4) {
                            if shelfStore.isZipping {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.65)
                                    .frame(width: 12, height: 12)
                            } else {
                                Image(systemName: "doc.zipper")
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            Text("Zip")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.primary.opacity(0.10),
                        hoverBackground: settings.accentColor.color.opacity(0.75),
                        normalForeground: .primary.opacity(0.86),
                        hoverForeground: .primary
                    ))
                    .disabled(shelfStore.isZipping)
                    .help("Compress all current Dropzone items into a timestamped .zip archive")
                }

                receiveToggleButton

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
                        .foregroundStyle(shelfStore.items.isEmpty ? Color.primary.opacity(0.28) : Color.primary.opacity(0.84))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(HoverCircleIconButtonStyle(
                    normalBackground: Color.primary.opacity(shelfStore.items.isEmpty ? 0.04 : 0.10),
                    hoverBackground: Color.red.opacity(0.65)
                ))
                .disabled(shelfStore.items.isEmpty)
                .help("Clear all staged references from Shelf")
            }
        }
    }

    private var receiveToggleButton: some View {
        let isPresented = localReceiveStore.isReceivePanelPresented
        let isLive = localReceiveStore.isSessionActive

        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                localReceiveStore.isReceivePanelPresented.toggle()
            }
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: "qrcode")
                    .font(.system(size: 10.5, weight: .semibold))
                Text("Receive")
                    .font(.system(size: 11, weight: .medium))
                if isLive {
                    Circle()
                        .fill(activeGreen)
                        .frame(width: 5.5, height: 5.5)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
        }
        .buttonStyle(HoverCapsuleButtonStyle(
            normalBackground: isPresented
                ? (isLive ? activeGreen.opacity(0.22) : Color.primary.opacity(0.16))
                : (isLive ? activeGreen.opacity(0.14) : Color.primary.opacity(0.10)),
            hoverBackground: isLive ? activeGreen.opacity(0.28) : Color.primary.opacity(0.20),
            normalForeground: isLive ? activeGreen : .primary.opacity(0.88),
            hoverForeground: isLive ? activeGreen : .primary
        ))
        .help("Scan to Send File over local Wi-Fi")
    }

    private func receiveStatusText(at date: Date) -> String {
        if localReceiveStore.activeUploadCount > 0 {
            return localReceiveStore.activeUploadCount == 1
                ? "Receiving file..."
                : "Receiving \(localReceiveStore.activeUploadCount) files..."
        }
        guard let deadline = localReceiveStore.inactivityDeadline else {
            return "Active"
        }
        let remaining = max(0, deadline.timeIntervalSince(date))
        let totalSeconds = Int(remaining.rounded(.down))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "Active · %02d:%02d", minutes, seconds)
    }
}
