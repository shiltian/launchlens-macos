import Foundation
import Security

enum AuthorizationSessionError: LocalizedError {
  case authorizationDenied
  case authorizationFailed(status: OSStatus)
  case executeNotAvailable
  case executionFailed(status: OSStatus)
  case shellDead

  var errorDescription: String? {
    switch self {
    case .authorizationDenied:
      return "Authorization was denied by the user."
    case .authorizationFailed(let status):
      return "Authorization failed (status \(status))."
    case .executeNotAvailable:
      return "Privileged execution API is not available on this system."
    case .executionFailed(let status):
      return "Privileged command execution failed (status \(status))."
    case .shellDead:
      return "The privileged shell is no longer running."
    }
  }
}

/// Manages a persistent root shell for the app's lifetime.
///
/// On first use, `AuthorizationExecuteWithPrivileges` launches `/bin/sh` as
/// root — this is the **only** password prompt.  The pipe fd stays open and
/// all subsequent commands are written to the shell's stdin / read from stdout,
/// with **zero** additional prompts.
final class AuthorizationSession {

  // MARK: - Types

  private typealias AuthExecFunc =
    @convention(c) (
      AuthorizationRef,
      UnsafePointer<CChar>,
      AuthorizationFlags,
      UnsafePointer<UnsafeMutablePointer<CChar>?>?,
      UnsafeMutablePointer<UnsafeMutablePointer<FILE>?>?
    ) -> OSStatus

  // MARK: - State

  private var authRef: AuthorizationRef?
  private let execFunc: AuthExecFunc?
  private var shellPipe: UnsafeMutablePointer<FILE>?
  private var shellFd: Int32 = -1

  // MARK: - Init

  init() {
    let path = "/System/Library/Frameworks/Security.framework/Security"
    if let handle = dlopen(path, RTLD_LAZY),
      let sym = dlsym(handle, "AuthorizationExecuteWithPrivileges")
    {
      execFunc = unsafeBitCast(sym, to: AuthExecFunc.self)
      NSLog("[AuthSession] Resolved AuthorizationExecuteWithPrivileges")
    } else {
      execFunc = nil
      NSLog("[AuthSession] WARNING: Could not resolve AuthorizationExecuteWithPrivileges")
    }
  }

  deinit {
    invalidate()
  }

  // MARK: - Public API

  var isAuthorized: Bool { shellFd >= 0 }

  /// Prompt for admin credentials (once) and launch a persistent root shell.
  func authorize() throws {
    if shellFd >= 0 {
      NSLog("[AuthSession] Already authorized (fd=%d), reusing", shellFd)
      return
    }

    guard let execFunc else {
      throw AuthorizationSessionError.executeNotAvailable
    }

    NSLog("[AuthSession] Creating authorization reference…")
    var ref: AuthorizationRef?
    var status = AuthorizationCreate(nil, nil, [], &ref)
    guard status == errAuthorizationSuccess, let createdRef = ref else {
      NSLog("[AuthSession] AuthorizationCreate FAILED (status=%d)", status)
      throw AuthorizationSessionError.authorizationFailed(status: status)
    }

    // NOTE: We intentionally skip AuthorizationCopyRights here.
    // On modern macOS, calling CopyRights with .preAuthorize and then
    // ExecuteWithPrivileges causes DOUBLE password prompts.
    // By going straight to ExecuteWithPrivileges, macOS shows exactly
    // ONE prompt for the user to authenticate.

    NSLog("[AuthSession] Authorization ref created — launching persistent root shell…")

    // Launch /bin/sh with NO arguments → persistent interactive-style shell
    // that reads commands from stdin (the pipe) and writes output to stdout.
    let cArgs: [UnsafeMutablePointer<CChar>?] = [nil]
    var pipe: UnsafeMutablePointer<FILE>?
    status = "/bin/sh".withCString { shPath in
      cArgs.withUnsafeBufferPointer { buf in
        execFunc(createdRef, shPath, [], buf.baseAddress, &pipe)
      }
    }

    guard status == errAuthorizationSuccess, let pipe else {
      AuthorizationFree(createdRef, [])
      NSLog("[AuthSession] Failed to launch privileged shell (status=%d)", status)
      throw AuthorizationSessionError.executionFailed(status: status)
    }

    authRef = createdRef
    shellPipe = pipe
    shellFd = fileno(pipe)
    NSLog("[AuthSession] Persistent root shell READY (fd=%d)", shellFd)
  }

  /// Execute a single tool as root through the persistent shell.
  func execute(tool: String, arguments: [String]) throws -> CommandExecutionResult {
    let shellCommand = ([tool] + arguments).map(Self.shellQuote).joined(separator: " ")
    return try executeScript(shellCommand)
  }

  /// Execute an arbitrary shell script through the persistent root shell.
  /// No additional password prompts — the shell is already running as root.
  func executeScript(_ script: String) throws -> CommandExecutionResult {
    try authorize()
    guard shellFd >= 0 else {
      throw AuthorizationSessionError.shellDead
    }

    // Unique sentinel so we know where this command's output ends.
    let sentinel = "__SM_\(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))__"
    // Wrap: run script, then printf sentinel with exit code on its own line.
    // Using printf instead of echo for portable behaviour across sh implementations.
    let wrapped = "\(script) 2>&1\nprintf '\\n\(sentinel)=%d\\n' $?\n"

    NSLog("[AuthSession] >>> Sending command (sentinel=%@, scriptLen=%d)", sentinel, script.count)

    // Write to shell stdin
    guard let data = wrapped.data(using: .utf8) else {
      throw AuthorizationSessionError.executionFailed(status: -1)
    }
    let bytesWritten = data.withUnsafeBytes { buf in
      write(shellFd, buf.baseAddress!, buf.count)
    }
    NSLog("[AuthSession] Wrote %d bytes to shell fd=%d", bytesWritten, shellFd)

    // Read from shell stdout until we see the sentinel line.
    var outputLines: [String] = []
    var exitCode: Int32 = 0
    var lineBuffer = Data()
    let readBuf = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
    defer { readBuf.deallocate() }

    outer: while true {
      let n = read(shellFd, readBuf, 4096)
      if n <= 0 {
        NSLog("[AuthSession] read() returned %d — shell pipe closed", n)
        shellFd = -1
        break
      }
      for i in 0..<n {
        let byte = readBuf[i]
        lineBuffer.append(byte)
        if byte == UInt8(ascii: "\n") {
          if let line = String(data: lineBuffer, encoding: .utf8) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("\(sentinel)=") {
              let codeStr =
                trimmed
                .replacingOccurrences(of: "\(sentinel)=", with: "")
              exitCode = Int32(codeStr) ?? 1
              break outer
            }
            if !trimmed.isEmpty {
              outputLines.append(trimmed)
            }
          }
          lineBuffer = Data()
        }
      }
    }

    let output = outputLines.joined(separator: "\n")
    NSLog(
      "[AuthSession] <<< Command done (exit=%d, outputLen=%d, lines=%d)",
      exitCode, output.count, outputLines.count)
    // Log first 300 chars for debugging parsing issues.
    let preview = String(output.prefix(300))
    NSLog("[AuthSession] <<< Output preview: %@", preview)
    return CommandExecutionResult(
      exitCode: exitCode,
      standardOutput: output,
      standardError: ""
    )
  }

  /// Destroy the shell and authorization token.
  func invalidate() {
    if shellFd >= 0 {
      let exitCmd = "exit 0\n"
      _ = exitCmd.withCString { ptr in
        write(shellFd, ptr, strlen(ptr))
      }
    }
    if let pipe = shellPipe {
      fclose(pipe)
      shellPipe = nil
      shellFd = -1
    }
    if let ref = authRef {
      AuthorizationFree(ref, [.destroyRights])
      authRef = nil
    }
    NSLog("[AuthSession] Session invalidated")
  }

  // MARK: - Helpers

  static func shellQuote(_ value: String) -> String {
    if value.isEmpty { return "''" }
    if value.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) == nil {
      return value
    }
    let escaped = value.replacingOccurrences(of: "'", with: "'\"'\"'")
    return "'\(escaped)'"
  }
}

// MARK: - CommandRunning adapter

/// Wraps an AuthorizationSession so it can be used anywhere a `CommandRunning`
/// is expected (e.g. the scanner reading `launchctl print-disabled system`).
struct PrivilegedCommandRunner: CommandRunning {
  let authSession: AuthorizationSession

  func run(executable: String, arguments: [String]) throws -> CommandExecutionResult {
    NSLog("[PrivilegedRunner] Running: %@ %@", executable, arguments.joined(separator: " "))
    return try authSession.execute(tool: executable, arguments: arguments)
  }
}
