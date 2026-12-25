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
