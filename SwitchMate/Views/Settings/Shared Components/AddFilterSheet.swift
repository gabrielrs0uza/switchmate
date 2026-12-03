import SwiftUI

struct SettingsFilterEntry: Identifiable, Hashable {
    let id = UUID()
    var text: String
}

struct AddFilterSheet: View {
    @Binding var isPresented: Bool
    @Binding var filterToAdd: SettingsFilterEntry
    var onAdd: (SettingsFilterEntry) -> Void

    var body: some View {
        VStack(spacing: 8) {
            TextField("Enter text to filter", text: $filterToAdd.text)
                .textFieldStyle(.roundedBorder)
                .padding(.vertical)

            HStack(spacing: 16) {
                Button("Cancel") {
                    isPresented = false
                }
                .buttonStyle(.automatic)
                .keyboardShortcut(.escape)

                Spacer()

                Button("Add") {
                    onAdd(filterToAdd)
                    filterToAdd = SettingsFilterEntry(text: "")
                    isPresented = false
                }
                .buttonStyle(.automatic)
                .keyboardShortcut(.return)
                .disabled(filterToAdd.text.isEmpty)
            }
        }
        .padding()
        .frame(width: 400)
    }
}
