import Foundation

enum LaunchctlServiceError: LocalizedError, Equatable {
  case unsupportedDomain
  case itemNotEditable
  case btmItemNotSupported

  var errorDescription: String? {
    switch self {
    case .unsupportedDomain:
      return "The selected startup item does not map to a supported launchctl domain."
    case .itemNotEditable:
      return "This item is read-only and cannot be modified in safe mode."
    case .btmItemNotSupported:
      return
        "This item is managed by Background Task Management and cannot be toggled via launchctl. Use System Settings → General → Login Items & Extensions instead."
    }
  }
}

struct LaunchctlService {
  let uid: uid_t

  init(uid: uid_t = getuid()) {
    self.uid = uid
  }

  /// Returns the single launchctl command needed to toggle enable/disable.
  func toggleCommand(for item: StartupItem) throws -> CommandInvocation {
    if !item.isEditable {
      throw LaunchctlServiceError.itemNotEditable
    }

    // BTM items (login items, apps, agents, background refresh) are not
    // managed by launchctl — they use the BackgroundTaskManagement framework.
    if item.source == .backgroundTask {
      throw LaunchctlServiceError.btmItemNotSupported
    }

    if item.isEnabled {
      return try disableCommand(for: item)
    }
    return try enableCommand(for: item)
  }

  /// `launchctl enable <domain>/<label>` — one command, takes effect on next boot/login.
  func enableCommand(for item: StartupItem) throws -> CommandInvocation {
    let domain = try domainString(for: item.domain)
    return CommandInvocation(
      executable: "/bin/launchctl",
      arguments: ["enable", "\(domain)/\(item.label)"],
      requiresAdmin: item.requiresAdmin,
      reason: "Enable launchd service \(item.label)"
    )
  }

  /// `launchctl disable <domain>/<label>` — one command, takes effect on next boot/login.
  func disableCommand(for item: StartupItem) throws -> CommandInvocation {
    let domain = try domainString(for: item.domain)
    return CommandInvocation(
      executable: "/bin/launchctl",
      arguments: ["disable", "\(domain)/\(item.label)"],
      requiresAdmin: item.requiresAdmin,
      reason: "Disable launchd service \(item.label)"
    )
  }

  /// Builds a shell script that stops, disables, and deletes a service
  /// in a single privileged execution.
  func removeScript(for item: StartupItem) throws -> String {
    let domain = try domainString(for: item.domain)
    let q = AuthorizationSession.shellQuote

    // 1. Try to bootout (stop) — ignore failure, the service may not be loaded.
    let bootout = "/bin/launchctl bootout \(q("\(domain)/\(item.label)")) 2>&1 || true"
    // 2. Mark as disabled so it won't reload.
    let disable = "/bin/launchctl disable \(q("\(domain)/\(item.label)")) 2>&1"
    // 3. Delete the plist file.
    let delete = "/bin/rm -f -- \(q(item.sourcePath)) 2>&1"

    return [bootout, disable, delete].joined(separator: "\n")
  }

  func disabledMap(
    for domain: StartupItemDomain,
    commandRunner: CommandRunning = ProcessCommandRunner()
  ) -> [String: Bool] {
    let domainString: String
    switch domain {
    case .guiUser:
      domainString = "gui/\(uid)"
    case .system:
      domainString = "system"
    case .unknown:
      return [:]
    }

    let result: CommandExecutionResult
    do {
      result = try commandRunner.run(
        executable: "/bin/launchctl",
        arguments: ["print-disabled", domainString]
      )
    } catch {
      NSLog(
        "[LaunchctlService] disabledMap(%@) command threw: %@",
        domainString, "\(error)")
      return [:]
    }

    NSLog(
      "[LaunchctlService] disabledMap(%@) exit=%d, outLen=%d, errLen=%d",
      domainString, result.exitCode,
      result.standardOutput.count, result.standardError.count)

    guard result.exitCode == 0 else {
      NSLog(
        "[LaunchctlService] disabledMap(%@) non-zero exit, returning empty",
        domainString)
      return [:]
    }

    return Self.parseDisabledMap(from: result.standardOutput)
  }

  static func parseDisabledMap(from output: String) -> [String: Bool] {
    var values: [String: Bool] = [:]
    let lines = output.split(separator: "\n")

    NSLog(
      "[LaunchctlService] parseDisabledMap: input length=%d, lines=%d",
      output.count, lines.count)

    // Log first 300 characters for debugging.
    let preview = String(output.prefix(300))
    NSLog("[LaunchctlService] parseDisabledMap preview: %@", preview)

    for rawLine in lines {
      let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
      if line.isEmpty { continue }

      // Robust approach: split on "=>" and extract label + bool.
      // Handles any characters in labels (/, +, etc.).
      guard let arrowRange = line.range(of: "=>") else {
        continue
      }

      let labelPart = line[line.startIndex..<arrowRange.lowerBound]
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
      let valuePart = line[arrowRange.upperBound...]
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: ";"))
        .trimmingCharacters(in: .whitespaces)

      guard !labelPart.isEmpty else { continue }

      // launchctl uses "true"/"false" on older macOS, "enabled"/"disabled" on newer.
      switch valuePart {
      case "true", "disabled":
        values[labelPart] = true
      case "false", "enabled":
        values[labelPart] = false
      default:
        NSLog(
          "[LaunchctlService] parseDisabledMap: skipping unrecognised value '%@' for label '%@'",
          valuePart, labelPart)
      }
    }

    NSLog("[LaunchctlService] parseDisabledMap: parsed %d entries", values.count)
    return values
  }

  private func domainString(for domain: StartupItemDomain) throws -> String {
    switch domain {
    case .guiUser:
      return "gui/\(uid)"
    case .system:
      return "system"
    case .unknown:
      // In power mode, force-editable items with unknown domain are
      // attempted against the system domain as a best-effort fallback.
      NSLog("[LaunchctlService] Unknown domain — falling back to system (power mode)")
      return "system"
    }
  }
}
