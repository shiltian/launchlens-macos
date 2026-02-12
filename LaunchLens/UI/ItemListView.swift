import SwiftUI

struct ItemListView: View {
  @StateObject private var viewModel = ItemsViewModel()

  // All selection / filter / interaction state lives here as @State,
  // not as @Published in the ViewModel, so SwiftUI can write to these
  // bindings during view evaluation without triggering objectWillChange.
  @State private var selectedFilter: ItemFilter = .all
  @State private var searchText: String = ""
  @State private var selectedItemIDs: Set<StartupItem.ID> = []
  @State private var showRemoveConfirmation: Bool = false
  @State private var isLogExpanded: Bool = false
  @State private var sortOrder = [KeyPathComparator(\StartupItem.label)]
  @AppStorage("powerMode") private var powerMode: Bool = false

  private var filteredItems: [StartupItem] {
    let filtered = viewModel.items.filter { item in
      guard selectedFilter.matches(item) else {
        return false
      }
      if searchText.isEmpty {
        return true
      }
      let query = searchText.lowercased()
      return item.label.lowercased().contains(query)
        || item.program.lowercased().contains(query)
        || item.source.displayName.lowercased().contains(query)
    }
    return filtered.sorted(using: sortOrder)
  }

  /// All selected items (resolved from IDs).
  private var selectedItems: [StartupItem] {
    viewModel.items.filter { selectedItemIDs.contains($0.id) }
  }

  /// The single selected item when exactly one is selected (for detail pane).
  private var singleSelectedItem: StartupItem? {
    selectedItems.count == 1 ? selectedItems.first : nil
  }

  /// Editable items within the selection.
  private var editableSelectedItems: [StartupItem] {
    selectedItems.filter(\.isEditable)
  }

  var body: some View {
    VStack(spacing: 0) {
      // Main content area
      NavigationSplitView {
        List(ItemFilter.allCases, selection: $selectedFilter) { filter in
          Label(filter.title, systemImage: sidebarIcon(for: filter))
            .tag(filter)
        }
        .navigationTitle("Sources")
      } content: {
        VStack(spacing: 0) {
          statusBanner
          Table(filteredItems, selection: $selectedItemIDs, sortOrder: $sortOrder) {
            TableColumn("Label", value: \.label)
            TableColumn("Source", value: \.source.displayName) { item in
              Text(item.source.displayName)
            }
            TableColumn("Status", value: \.status.rawValue) { item in
              StatusBadge(status: item.status)
            }
            TableColumn("Program", value: \.program) { item in
              Text(item.program)
                .lineLimit(1)
            }
          }
          .overlay {
            if viewModel.isLoading {
              ProgressView("Refreshing...")
            }
          }

          // Selection summary bar
          if !selectedItemIDs.isEmpty {
            selectionBar
          }
        }
        .navigationTitle("Startup Items")
      } detail: {
        detailPane
      }
      .navigationSplitViewStyle(.balanced)

      // Collapsible operation log at the bottom
      operationLogPanel
    }
    .searchable(text: $searchText, placement: .toolbar)
    .task {
      viewModel.refresh()
    }
    .onChange(of: powerMode) { _ in
      viewModel.reapplyPowerMode()
    }
    .toolbar {
      ToolbarItemGroup {
        Button {
          viewModel.authorize()
        } label: {
          Label(
            viewModel.isAuthorized ? "Authenticated" : "Unlock",
            systemImage: viewModel.isAuthorized ? "lock.open.fill" : "lock.fill"
          )
        }
        .disabled(viewModel.isAuthorized)
        .help(
          viewModel.isAuthorized
            ? "Admin access is active"
            : "Authenticate to scan system items and Background Tasks")

        Button {
          viewModel.refresh()
        } label: {
          Label("Refresh", systemImage: "arrow.clockwise")
        }
        .keyboardShortcut("r", modifiers: [.command])

        Button(toggleButtonTitle) {
          performToggle()
        }
        .disabled(editableSelectedItems.isEmpty)
        .keyboardShortcut("t", modifiers: [.command])

        Button("Remove") {
          showRemoveConfirmation = true
        }
        .disabled(editableSelectedItems.isEmpty)
      }

      ToolbarItemGroup {
        Menu {
          Toggle("Backup Before Remove", isOn: $viewModel.backupBeforeRemove)
          Divider()
          Button("Export Backups…") {
            viewModel.exportBackups()
          }
          Button("Import Backups…") {
            viewModel.importBackups()
          }
        } label: {
          Label("More", systemImage: "ellipsis.circle")
        }
      }
    }
    .alert(
      removeAlertTitle,
      isPresented: $showRemoveConfirmation
    ) {
      Button("Remove", role: .destructive) {
        performRemove()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(removeAlertMessage)
    }
  }

  // MARK: - Actions

  private func performToggle() {
    let targets = editableSelectedItems
    guard !targets.isEmpty else { return }

    if targets.count == 1, let item = targets.first {
      viewModel.toggleItem(item)
    } else {
      viewModel.toggleItems(targets)
    }
  }

  private func performRemove() {
    let targets = editableSelectedItems
    guard !targets.isEmpty else { return }

    if targets.count == 1, let item = targets.first {
      viewModel.removeItem(item)
    } else {
      viewModel.removeItems(targets)
    }
    selectedItemIDs.subtract(targets.map(\.id))
  }

  // MARK: - Computed labels

  private var toggleButtonTitle: String {
    let targets = editableSelectedItems
    if targets.isEmpty {
      return "Toggle"
    }
    if targets.count == 1, let item = targets.first {
      return item.isEnabled ? "Disable" : "Enable"
    }

    let enabledCount = targets.filter(\.isEnabled).count
    let disabledCount = targets.count - enabledCount
    if enabledCount > 0 && disabledCount > 0 {
      return "Toggle (\(targets.count))"
    }
    return enabledCount > 0 ? "Disable (\(enabledCount))" : "Enable (\(disabledCount))"
  }

  private var removeAlertTitle: String {
    let count = editableSelectedItems.count
    if count <= 1 {
      return "Remove Selected Item?"
    }
    return "Remove \(count) Items?"
  }

  private var removeAlertMessage: String {
    let targets = editableSelectedItems
    if targets.count == 1, let item = targets.first {
      return "This will disable and delete \(item.label)."
    }
    let labels = targets.prefix(5).map(\.label).joined(separator: ", ")
    let suffix = targets.count > 5 ? " and \(targets.count - 5) more" : ""
    return "This will disable and delete: \(labels)\(suffix)."
  }

  // MARK: - Subviews

  @ViewBuilder
  private var selectionBar: some View {
    let editable = editableSelectedItems.count
    let total = selectedItemIDs.count
    HStack {
      Text("\(total) selected")
        .fontWeight(.medium)
      if editable < total {
        Text("(\(editable) editable)")
          .foregroundStyle(.secondary)
      }
      Spacer()
      Button("Select All") {
        selectedItemIDs = Set(filteredItems.map(\.id))
      }
      .buttonStyle(.borderless)
      Button("Deselect All") {
        selectedItemIDs.removeAll()
      }
      .buttonStyle(.borderless)
    }
    .font(.caption)
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
    .background(.bar)
  }

  @ViewBuilder
  private var detailPane: some View {
    if selectedItems.count > 1 {
      MultiSelectionDetailView(items: selectedItems)
        .navigationTitle("\(selectedItems.count) Items Selected")
    } else {
      ItemDetailView(item: singleSelectedItem)
        .navigationTitle(singleSelectedItem?.label ?? "Details")
    }
  }

  @ViewBuilder
  private var statusBanner: some View {
    if let errorMessage = viewModel.errorMessage {
      HStack {
        Text(errorMessage)
          .frame(maxWidth: .infinity, alignment: .leading)
        if viewModel.showOpenLoginItems {
          Button("Open Login Items & Extensions") {
            openLoginItemsSettings()
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      }
      .padding(8)
      .background(.red.opacity(0.15))
      .foregroundStyle(.red)
    } else if let infoMessage = viewModel.infoMessage {
      Text(infoMessage)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(.green.opacity(0.15))
        .foregroundStyle(.green)
    }
  }

  private func openLoginItemsSettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
      NSWorkspace.shared.open(url)
    }
  }

  // MARK: - Operation Log Panel

  @ViewBuilder
  private var operationLogPanel: some View {
    VStack(spacing: 0) {
      Divider()

      // Header bar — always visible, acts as the fold/unfold toggle
      Button {
        withAnimation(.easeInOut(duration: 0.2)) {
          isLogExpanded.toggle()
        }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: isLogExpanded ? "chevron.down" : "chevron.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(width: 12)

          Text("Operation Log")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary)

          if !viewModel.logEntries.isEmpty {
            Text("(\(viewModel.logEntries.count))")
              .font(.caption)
              .foregroundStyle(.secondary)
          }

          // Show latest entry inline when collapsed
          if !isLogExpanded, let latest = viewModel.logEntries.first {
            Text("—")
              .foregroundStyle(.tertiary)
              .font(.caption)
            Text(latest.succeeded ? "OK" : "ERR")
              .font(.caption.weight(.semibold))
              .foregroundStyle(latest.succeeded ? .green : .red)
            Text(latest.action)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }

          Spacer()

          if !viewModel.logEntries.isEmpty && isLogExpanded {
            Button("Clear") {
              viewModel.clearLog()
            }
            .font(.caption)
            .buttonStyle(.borderless)
          }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .background(.bar)

      // Expandable log content
      if isLogExpanded {
        Divider()
        if viewModel.logEntries.isEmpty {
          Text("No operations yet.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
              ForEach(viewModel.logEntries.prefix(100)) { entry in
                logEntryRow(entry)
                Divider()
              }
            }
          }
          .frame(height: 180)
        }
      }
    }
  }

  @ViewBuilder
  private func logEntryRow(_ entry: OperationLogEntry) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Text(entry.succeeded ? "OK" : "ERR")
        .font(.caption.weight(.bold).monospaced())
        .foregroundStyle(entry.succeeded ? .green : .red)
        .frame(width: 28, alignment: .leading)

      VStack(alignment: .leading, spacing: 2) {
        HStack {
          Text(entry.action)
            .font(.caption.weight(.medium))
          Spacer()
          Text(Self.logDateFormatter.string(from: entry.timestamp))
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
        Text(entry.details)
          .font(.caption2.monospaced())
          .foregroundStyle(.secondary)
          .lineLimit(2)
          .textSelection(.enabled)
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 6)
  }

  private static let logDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .none
    formatter.timeStyle = .medium
    return formatter
  }()

  private func sidebarIcon(for filter: ItemFilter) -> String {
    switch filter {
    case .all:
      return "square.grid.2x2"
    case .userLaunchAgents:
      return "person"
    case .localLaunchAgents:
      return "person.3"
    case .localLaunchDaemons:
      return "cpu"
    case .backgroundItems:
      return "shield"
    }
  }
}

// MARK: - Multi-selection detail view

private struct MultiSelectionDetailView: View {
  let items: [StartupItem]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        GroupBox("Selection Summary") {
          Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
              Text("Total selected")
                .foregroundStyle(.secondary)
              Text("\(items.count)")
            }
            GridRow {
              Text("Enabled")
                .foregroundStyle(.secondary)
              Text("\(items.filter { $0.status == .enabled }.count)")
                .foregroundStyle(.green)
            }
            GridRow {
              Text("Disabled")
                .foregroundStyle(.secondary)
              Text("\(items.filter { $0.status == .disabled }.count)")
                .foregroundStyle(.orange)
            }
            GridRow {
              Text("Read-only")
                .foregroundStyle(.secondary)
              Text("\(items.filter { $0.status == .readOnly }.count)")
                .foregroundStyle(.gray)
            }
            GridRow {
              Text("Editable")
                .foregroundStyle(.secondary)
              Text("\(items.filter(\.isEditable).count)")
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.top, 6)
        }

        GroupBox("Selected Items") {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(items) { item in
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text(item.label)
                    .fontWeight(.medium)
                  Text(item.source.displayName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                StatusBadge(status: item.status)
              }
              .padding(.vertical, 6)
              .padding(.horizontal, 4)
              if item.id != items.last?.id {
                Divider()
              }
            }
          }
          .padding(.top, 6)
        }
      }
      .padding()
    }
  }
}

// MARK: - Status badge

struct StatusBadge: View {
  let status: StartupItemStatus

  var body: some View {
    Text(text)
      .font(.caption.weight(.semibold))
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(color.opacity(0.2))
      .foregroundStyle(color)
      .clipShape(Capsule())
  }

  private var text: String {
    switch status {
    case .enabled:
      return "Enabled"
    case .disabled:
      return "Disabled"
    case .readOnly:
      return "ReadOnly"
    case .unknown:
      return "Unknown"
    }
  }

  private var color: Color {
    switch status {
    case .enabled:
      return .green
    case .disabled:
      return .orange
    case .readOnly:
      return .gray
    case .unknown:
      return .blue
    }
  }
}
