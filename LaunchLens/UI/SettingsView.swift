import SwiftUI

struct SettingsView: View {
  @AppStorage("powerMode") private var powerMode: Bool = false

  var body: some View {
    Form {
      Section {
        Toggle(isOn: $powerMode) {
          VStack(alignment: .leading, spacing: 4) {
            Text("Power Mode")
              .fontWeight(.semibold)
            Text(
              "Allow editing Background Task items that are normally read-only. "
                + "Use with caution — modifying system-managed items may cause "
                + "unexpected behaviour."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
          }
        }
      } header: {
        Label("Advanced", systemImage: "bolt.fill")
      }
    }
    .formStyle(.grouped)
    .frame(width: 460, height: 180)
  }
}
