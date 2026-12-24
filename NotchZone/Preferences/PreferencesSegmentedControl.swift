import AppKit
import SwiftUI

struct PreferencesSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let title: (Option) -> String
    let onSelect: (Option) -> Void

    var body: some View {
        Picker("", selection: Binding(
            get: { selection },
            set: { newValue in
                guard newValue != selection else { return }
                DispatchQueue.main.async {
                    onSelect(newValue)
                }
            }
        )) {
            ForEach(options, id: \.self) { option in
                Text(title(option)).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .pointerOnHover()
    }
}

struct PreferencesConfirmModal: View {
    let title: String
    let message: String
    let confirmTitle: String
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(.red)

                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)

                HStack(spacing: 10) {
                    Button {
                        onCancel()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 12, weight: .medium))
                            .frame(minWidth: 92)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.secondary.opacity(0.18),
                        hoverBackground: Color.secondary.opacity(0.32),
                        normalForeground: .primary,
                        hoverForeground: .primary
                    ))

                    Button {
                        onConfirm()
                    } label: {
                        Text(confirmTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .frame(minWidth: 112)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(HoverCapsuleButtonStyle(
                        normalBackground: Color.red.opacity(0.90),
                        hoverBackground: Color.red,
                        normalForeground: .white,
                        hoverForeground: .white
                    ))
                }
                .padding(.top, 2)
            }
            .padding(20)
            .frame(maxWidth: 340)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .windowBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.35), radius: 20, y: 8)
        }
    }
}
