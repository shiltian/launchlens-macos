import Foundation

enum BackupServiceError: LocalizedError {
  case unableToLoadBackups
  case invalidImportFile

  var errorDescription: String? {
    switch self {
    case .unableToLoadBackups:
      return "Unable to load backup records."
    case .invalidImportFile:
      return "The selected file is not a valid backup export."
    }
  }
}

final class BackupService {
  private let fileManager: FileManager
  private let encoder: JSONEncoder
  private let decoder: JSONDecoder
  private let backupDirectory: URL

  init(fileManager: FileManager = .default) {
    self.fileManager = fileManager
    self.encoder = JSONEncoder()
    self.decoder = JSONDecoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    decoder.dateDecodingStrategy = .iso8601

    let appSupport =
      fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: "\(NSHomeDirectory())/Library/Application Support")
    self.backupDirectory =
      appSupport
      .appendingPathComponent("LaunchLens", isDirectory: true)
      .appendingPathComponent("backups", isDirectory: true)
  }

  func ensureBackupDirectoryExists() throws {
    try fileManager.createDirectory(
      at: backupDirectory,
      withIntermediateDirectories: true
    )
  }

  @discardableResult
  func backup(item: StartupItem, helperClient: PrivilegedCommandExecuting) throws -> BackupRecord {
    try ensureBackupDirectoryExists()
    let base64Data = try helperClient.readFileAsBase64(
      at: item.sourcePath,
      requiresAdmin: item.requiresAdmin
    )

    let record = BackupRecord(
      originalPath: item.sourcePath,
      label: item.label,
      plistDataBase64: base64Data
    )

    let url = backupDirectory.appendingPathComponent("\(record.id).json")
    let data = try encoder.encode(record)
    try data.write(to: url, options: [.atomic])
    return record
  }

  func listBackups() throws -> [BackupRecord] {
    try ensureBackupDirectoryExists()
    let files = try fileManager.contentsOfDirectory(
      at: backupDirectory,
      includingPropertiesForKeys: nil
    )
    var records: [BackupRecord] = []
    for fileURL in files where fileURL.pathExtension.lowercased() == "json" {
      do {
        let data = try Data(contentsOf: fileURL)
        let record = try decoder.decode(BackupRecord.self, from: data)
        records.append(record)
      } catch {
        continue
      }
    }
    return records.sorted { $0.createdAt > $1.createdAt }
  }

  func exportBackups(to destinationURL: URL) throws {
    let records = try listBackups()
    let data = try encoder.encode(records)
    try data.write(to: destinationURL, options: [.atomic])
  }

  func importBackups(from sourceURL: URL) throws -> Int {
    try ensureBackupDirectoryExists()
    let data = try Data(contentsOf: sourceURL)
    guard let records = try? decoder.decode([BackupRecord].self, from: data) else {
      throw BackupServiceError.invalidImportFile
    }

    var importedCount = 0
    for record in records {
      let destination = backupDirectory.appendingPathComponent("\(record.id).json")
      if fileManager.fileExists(atPath: destination.path) {
        continue
      }
      let recordData = try encoder.encode(record)
      try recordData.write(to: destination, options: [.atomic])
      importedCount += 1
    }

    return importedCount
  }
}
