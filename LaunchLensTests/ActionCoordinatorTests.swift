import XCTest

@testable import LaunchLens

private final class MockHelperClient: PrivilegedCommandExecuting {
  var executedCommands: [CommandInvocation] = []
  var executedScripts: [String] = []
  var deletedFiles: [(path: String, requiresAdmin: Bool)] = []

  func execute(_ command: CommandInvocation) throws -> CommandExecutionResult {
    executedCommands.append(command)
    return CommandExecutionResult(exitCode: 0, standardOutput: "ok", standardError: "")
  }

  func executeScript(_ script: String) throws -> CommandExecutionResult {
    executedScripts.append(script)
    return CommandExecutionResult(exitCode: 0, standardOutput: "ok", standardError: "")
  }

  func deleteFile(at path: String, requiresAdmin: Bool) throws {
    deletedFiles.append((path: path, requiresAdmin: requiresAdmin))
  }

  func readFileAsBase64(at path: String, requiresAdmin: Bool) throws -> String {
    Data("test".utf8).base64EncodedString()
  }
}

@MainActor
final class ActionCoordinatorTests: XCTestCase {
  func testToggleRunsExactlyOneCommand() throws {
    let helper = MockHelperClient()
    let coordinator = ActionCoordinator(
      launchctlService: LaunchctlService(uid: 501),
      helperClient: helper,
      backupService: BackupService(),
      logStore: OperationLogStore()
    )

    let item = StartupItem(
      label: "com.example.daemon",
      program: "/usr/bin/true",
      programArguments: ["/usr/bin/true"],
      runAtLoad: true,
      keepAliveDescription: nil,
      plistDisabledFlag: nil,
      sourcePath: "/Library/LaunchDaemons/com.example.daemon.plist",
      source: .localLaunchDaemon,
      domain: .system,
      status: .enabled,
      requiresAdmin: true,
      readOnlyReason: nil,
      rawPlistXML: nil,
      additionalInfo: [:]
    )

    let newStatus = try coordinator.toggle(item: item)
    XCTAssertEqual(newStatus, .disabled)
    // Exactly one command — no multiple prompts.
    XCTAssertEqual(helper.executedCommands.count, 1)
    XCTAssertTrue(helper.executedCommands[0].arguments.contains("disable"))
  }

  func testRemoveUsesOneScript() throws {
    let helper = MockHelperClient()
    let coordinator = ActionCoordinator(
      launchctlService: LaunchctlService(uid: 501),
      helperClient: helper,
      backupService: BackupService(),
      logStore: OperationLogStore()
    )

    let item = StartupItem(
      label: "com.example.system",
      program: "/usr/bin/true",
      programArguments: ["/usr/bin/true"],
      runAtLoad: true,
      keepAliveDescription: nil,
      plistDisabledFlag: nil,
      sourcePath: "/Library/LaunchDaemons/com.example.system.plist",
      source: .localLaunchDaemon,
      domain: .system,
      status: .enabled,
      requiresAdmin: true,
      readOnlyReason: nil,
      rawPlistXML: nil,
      additionalInfo: [:]
    )

    try coordinator.remove(item: item, backupBeforeRemove: false)

    // Remove uses executeScript — one privileged invocation, not multiple.
    XCTAssertEqual(helper.executedScripts.count, 1)
    let script = helper.executedScripts[0]
    XCTAssertTrue(script.contains("bootout"))
    XCTAssertTrue(script.contains("disable"))
    XCTAssertTrue(script.contains("rm"))
    // No separate deleteFile calls.
    XCTAssertTrue(helper.deletedFiles.isEmpty)
  }
}
