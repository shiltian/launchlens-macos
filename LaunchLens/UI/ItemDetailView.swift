import SwiftUI

struct ItemDetailView: View {
  let item: StartupItem?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        if let item {
          GroupBox("Item Details") {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
              detailRow("Label", item.label)
              detailRow("Source", item.source.displayName)
              detailRow("Program", item.program)
              detailRow("Path", item.sourcePath)
              detailRow("RunAtLoad", item.runAtLoad ? "true" : "false")
              detailRow("Status", item.status.rawValue)
              detailRow("Needs Admin", item.requiresAdmin ? "yes" : "no")
              if let keepAliveDescription = item.keepAliveDescription {
                detailRow("KeepAlive", keepAliveDescription)
              }
              if let reason = item.readOnlyReason {
                detailRow("Read-only reason", reason)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 6)
          }

          if !item.additionalInfo.isEmpty {
            GroupBox("Additional Info") {
              VStack(alignment: .leading, spacing: 6) {
                ForEach(item.additionalInfo.keys.sorted(), id: \.self) { key in
                  Text("\(key): \(item.additionalInfo[key, default: ""])")
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.top, 6)
            }
          }

          GroupBox("Raw Plist") {
            Text(item.rawPlistXML ?? "<No raw plist available>")
              .font(.system(.body, design: .monospaced))
              .frame(maxWidth: .infinity, alignment: .leading)
              .textSelection(.enabled)
              .padding(.top, 6)
          }
        } else {
          VStack(spacing: 8) {
            Image(systemName: "sidebar.left")
              .font(.largeTitle)
              .foregroundStyle(.secondary)
            Text("No Item Selected")
              .font(.headline)
            Text("Select an item from the table to inspect details.")
              .foregroundStyle(.secondary)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .padding()
    }
  }

  @ViewBuilder
  private func detailRow(_ title: String, _ value: String) -> some View {
    GridRow {
      Text(title)
        .foregroundStyle(.secondary)
      Text(value)
        .textSelection(.enabled)
    }
  }
}
