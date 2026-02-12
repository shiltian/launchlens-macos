import Foundation

struct BackupRecord: Identifiable, Codable, Hashable {
  let id: String
  let createdAt: Date
  let originalPath: String
  let label: String
  let plistDataBase64: String

  init(
    id: String = UUID().uuidString,
    createdAt: Date = Date(),
    originalPath: String,
    label: String,
    plistDataBase64: String
  ) {
    self.id = id
    self.createdAt = createdAt
    self.originalPath = originalPath
    self.label = label
    self.plistDataBase64 = plistDataBase64
  }
}
