import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct AirDropView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var notchState: NotchState

    @State private var isDropTargeted = false
    @State private var isHovered = false
    @State private var statusMessage: String?
    @State private var statusResetTask: Task<Void, Never>?

    var body: some View {
        Button(action: openFilePicker) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(isDropTargeted ? 0.16 : (isHovered ? 0.10 : 0.05)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isDropTargeted ? settings.accentColor.color : Color.white.opacity(isHovered ? 0.28 : 0.14),
                                style: StrokeStyle(lineWidth: isDropTargeted ? 1.75 : 1, dash: [6, 4])
                            )
                    )

                VStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(isDropTargeted || isHovered ? settings.accentColor.color : .white.opacity(0.85))
                        .symbolEffect(.pulse, isActive: isDropTargeted)

                    Text(statusMessage ?? (isDropTargeted ? "Release to open AirDrop" : "Drop files here for instant AirDrop"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))

                    Text("Click to select files manually")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(16)
                .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
        .onDisappear {
            if isHovered {
                isHovered = false
                NSCursor.pop()
            }
            statusResetTask?.cancel()
        }
        .help("Drop files or click to send via AirDrop")
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private func openFilePicker() {
        AirDropService.chooseFilesAndSend(
            onWillPresent: {
                notchState.isPresentingModal = true
            },
            onDidFinish: { count, launched in
                notchState.isPresentingModal = false
                guard count > 0 else { return }
                showStatus(for: count, launched: launched)
            }
        )
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        Task {
            var urls: [URL] = []
            for provider in fileProviders {
                if let url = await ShelfView.loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            guard !urls.isEmpty else { return }
            let launched = AirDropService.send(urls: urls)
            showStatus(for: urls.count, launched: launched)
        }
        return true
    }

    private func showStatus(for count: Int, launched: Bool) {
        statusResetTask?.cancel()
        if launched {
            let noun = count == 1 ? "item" : "items"
            statusMessage = "Opening AirDrop for \(count) \(noun)..."
        } else {
            statusMessage = "AirDrop is unavailable on this Mac"
        }

        statusResetTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            statusMessage = nil
        }
    }
}
