import Foundation

struct OperationLogEntry: Identifiable, Hashable {
  let id: UUID
  let timestamp: Date
  let action: String
  let details: String
  let succeeded: Bool

  init(
    id: UUID = UUID(),
    timestamp: Date = Date(),
    action: String,
    details: String,
    succeeded: Bool
  ) {
    self.id = id
    self.timestamp = timestamp
    self.action = action
    self.details = details
    self.succeeded = succeeded
  }
}

final class OperationLogStore: ObservableObject {
  @Published private(set) var entries: [OperationLogEntry] = []
  private let maxEntries: Int

  init(maxEntries: Int = 500) {
    self.maxEntries = maxEntries
  }

  func append(action: String, details: String, succeeded: Bool) {
    entries.insert(
      OperationLogEntry(action: action, details: details, succeeded: succeeded),
      at: 0
    )
    if entries.count > maxEntries {
      entries.removeLast(entries.count - maxEntries)
    }
  }

  func clear() {
    entries.removeAll()
  }
}
