import Foundation

protocol CommandRunning {
  func run(executable: String, arguments: [String]) throws -> CommandExecutionResult
}

struct ProcessCommandRunner: CommandRunning {
  func run(executable: String, arguments: [String]) throws -> CommandExecutionResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments

    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr

    try process.run()
    process.waitUntilExit()

    let outData = stdout.fileHandleForReading.readDataToEndOfFile()
    let errData = stderr.fileHandleForReading.readDataToEndOfFile()

    return CommandExecutionResult(
      exitCode: process.terminationStatus,
      standardOutput: String(data: outData, encoding: .utf8) ?? "",
      standardError: String(data: errData, encoding: .utf8) ?? ""
    )
  }
}
