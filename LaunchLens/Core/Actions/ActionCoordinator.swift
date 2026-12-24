import Foundation

enum ActionCoordinatorError: LocalizedError {
  case commandFailed(command: String, stderr: String)

  var errorDescription: String? {
    switch self {
    case .commandFailed(let command, let stderr):
      if stderr.isEmpty {
        return "Command failed: \(command)"
      }
      return "Command failed: \(command)\n\(stderr)"
    }
  }
}

final class ActionCoordinator {
  private let launchctlService: LaunchctlService
  private let helperClient: PrivilegedCommandExecuting
  private let backupService: BackupService
  private let logStore: OperationLogStore

  init(
    launchctlService: LaunchctlService = LaunchctlService(),
    helperClient: PrivilegedCommandExecuting = PrivilegedHelperClient(),
    backupService: BackupService = BackupService(),
    logStore: OperationLogStore
  ) {
    self.launchctlService = launchctlService
    self.helperClient = helperClient
    self.backupService = backupService
    self.logStore = logStore
  }

  /// Toggle enable/disable — runs exactly ONE privileged command (one prompt).
  func toggle(item: StartupItem) throws -> StartupItemStatus {
    let command = try launchctlService.toggleCommand(for: item)
    let result = try helperClient.execute(command)

    let success = result.exitCode == 0
    Task { @MainActor in
      logStore.append(
        action: item.isEnabled ? "Disable" : "Enable",
        details: "\(command.renderedCommand)\n\(result.standardOutput)",
        succeeded: success
      )
    }

    if !success {
      throw ActionCoordinatorError.commandFailed(
        command: command.renderedCommand,
        stderr: result.standardOutput
      )
    }

    return item.isEnabled ? .disabled : .enabled
  }

  /// Remove: backup (optional) → bootout+disable+delete in ONE privileged script (one prompt).
  func remove(item: StartupItem, backupBeforeRemove: Bool) throws {
    guard item.isEditable else {
      throw LaunchctlServiceError.itemNotEditable
    }
    if item.source == .backgroundTask {
      throw LaunchctlServiceError.btmItemNotSupported
    }

    if backupBeforeRemove {
      let backup = try backupService.backup(item: item, helperClient: helperClient)
      Task { @MainActor in
        logStore.append(
          action: "Backup",
          details: "Saved backup \(backup.id) for \(item.sourcePath)",
          succeeded: true
        )
      }
    }

    // Build a single shell script: bootout (ignore failure) + disable + rm.
    let script = try launchctlService.removeScript(for: item)
    let result = try helperClient.executeScript(script)

    let success = result.exitCode == 0
    Task { @MainActor in
      logStore.append(
        action: "Remove",
        details: "Script for \(item.label):\n\(script)\n\nOutput:\n\(result.standardOutput)",
        succeeded: success
      )
    }

    if !success {
      throw ActionCoordinatorError.commandFailed(
        command: "remove \(item.label)",
        stderr: result.standardOutput
      )
    }
  }

  func exportBackups(to destinationURL: URL) throws {
    try backupService.exportBackups(to: destinationURL)
    Task { @MainActor in
      logStore.append(
        action: "Backup Export",
        details: "Exported backups to \(destinationURL.path)",
        succeeded: true
      )
    }
  }

  func importBackups(from sourceURL: URL) throws -> Int {
    let count = try backupService.importBackups(from: sourceURL)
    Task { @MainActor in
      logStore.append(
        action: "Backup Import",
        details: "Imported \(count) backup record(s) from \(sourceURL.path)",
        succeeded: true
      )
    }
    return count
  }
}
