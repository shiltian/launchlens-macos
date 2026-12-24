import Foundation

enum PrivilegedHelperError: LocalizedError {
  case commandFailed(message: String)

  var errorDescription: String? {
    switch self {
    case .commandFailed(let message):
      return message
    }
  }
}

final class PrivilegedHelperClient: PrivilegedCommandExecuting {
  private let commandRunner: CommandRunning
  private let authSession: AuthorizationSession

  init(
    commandRunner: CommandRunning = ProcessCommandRunner(),
    authSession: AuthorizationSession = AuthorizationSession()
  ) {
    self.commandRunner = commandRunner
    self.authSession = authSession
  }

  /// Execute a single command.  Admin commands go through the authorization session.
  func execute(_ command: CommandInvocation) throws -> CommandExecutionResult {
    if command.requiresAdmin {
      return try authSession.execute(tool: command.executable, arguments: command.arguments)
    }
    return try commandRunner.run(executable: command.executable, arguments: command.arguments)
  }

  /// Execute a full shell script as root in one privileged invocation (one prompt).
  func executeScript(_ script: String) throws -> CommandExecutionResult {
    try authSession.executeScript(script)
  }

  func deleteFile(at path: String, requiresAdmin: Bool) throws {
    let command = CommandInvocation(
      executable: "/bin/rm",
      arguments: ["-f", "--", path],
      requiresAdmin: requiresAdmin,
      reason: "Delete plist at \(path)"
    )
    let result = try execute(command)
    if result.exitCode != 0 {
      throw PrivilegedHelperError.commandFailed(
        message: "Delete failed for \(path): \(result.standardOutput)"
      )
    }
  }

  func readFileAsBase64(at path: String, requiresAdmin: Bool) throws -> String {
    if !requiresAdmin {
      let data = try Data(contentsOf: URL(fileURLWithPath: path))
      return data.base64EncodedString()
    }

    let result = try execute(
      CommandInvocation(
        executable: "/usr/bin/base64",
        arguments: [path],
        requiresAdmin: true,
        reason: "Read protected plist for backup"
      )
    )
    if result.exitCode != 0 {
      throw PrivilegedHelperError.commandFailed(
        message: "Unable to read protected file \(path): \(result.standardOutput)"
      )
    }
    return result.standardOutput
      .split(separator: "\n")
      .joined()
  }
}
