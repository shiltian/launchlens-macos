import Foundation

struct CommandInvocation: Codable, Hashable {
  let executable: String
  let arguments: [String]
  let requiresAdmin: Bool
  let reason: String
  let allowFailure: Bool

  init(
    executable: String,
    arguments: [String] = [],
    requiresAdmin: Bool = false,
    reason: String,
    allowFailure: Bool = false
  ) {
    self.executable = executable
    self.arguments = arguments
    self.requiresAdmin = requiresAdmin
    self.reason = reason
    self.allowFailure = allowFailure
  }

  var renderedCommand: String {
    ([executable] + arguments).joined(separator: " ")
  }
}

struct CommandExecutionResult: Codable, Hashable {
  let exitCode: Int32
  let standardOutput: String
  let standardError: String
}

protocol PrivilegedCommandExecuting {
  func execute(_ command: CommandInvocation) throws -> CommandExecutionResult
  /// Run an arbitrary shell script as root in a single privileged invocation.
  func executeScript(_ script: String) throws -> CommandExecutionResult
  func deleteFile(at path: String, requiresAdmin: Bool) throws
  func readFileAsBase64(at path: String, requiresAdmin: Bool) throws -> String
}

struct HelperRequest: Codable, Hashable {
  enum Operation: String, Codable {
    case runCommand
    case deleteFile
    case readBase64File
  }

  let operation: Operation
  let command: CommandInvocation?
  let path: String?
}

struct HelperResponse: Codable, Hashable {
  let success: Bool
  let result: CommandExecutionResult?
  let payload: String?
  let error: String?
}
