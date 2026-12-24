import Foundation

// MARK: - Parsed BTM types

/// The type of a record in the BTM database, parsed from the `Type:` field.
enum BTMItemType: String, Codable, Hashable {
  case developer  // 0x20  — grouping container, not an actual item
  case app  // 0x2   — application registered as background/login item
  case loginItem  // 0x4   — login item (opens at login)
  case agent  // 0x8   — modern launch agent (SMAppService)
  case legacyAgent  // 0x10008 — traditional launchd agent (plist)
  case legacyDaemon  // 0x10010 — traditional launchd daemon (plist)
  case backgroundRefresh  // 0x1000  — background app refresh task
  case spotlight  // 0x40  — spotlight importer
  case quicklook  // 0x800 — quick look extension
  case unknown

  /// Parse from the raw Type field, e.g. "legacy agent (0x10008)".
  init(rawField: String) {
    let lower = rawField.lowercased()
    if lower.contains("legacy agent") || lower.contains("0x10008") {
      self = .legacyAgent
    } else if lower.contains("legacy daemon") || lower.contains("0x10010") {
      self = .legacyDaemon
    } else if lower.contains("login item") || lower.contains("0x4") {
      self = .loginItem
    } else if lower.contains("background app refresh") || lower.contains("0x1000") {
      self = .backgroundRefresh
    } else if lower.contains("quicklook") || lower.contains("0x800") {
      self = .quicklook
    } else if lower.contains("spotlight") || lower.contains("0x40") {
      self = .spotlight
    } else if lower.contains("developer") || lower.contains("0x20") {
      self = .developer
    } else if lower.contains("agent") || lower == "agent (0x8)" {
      self = .agent
    } else if lower.contains("app") || lower.contains("0x2") {
      self = .app
    } else {
      self = .unknown
    }
  }

  var displayName: String {
    switch self {
    case .developer: return "Developer"
    case .app: return "App"
    case .loginItem: return "Login Item"
    case .agent: return "Agent"
    case .legacyAgent: return "Legacy Agent"
    case .legacyDaemon: return "Legacy Daemon"
    case .backgroundRefresh: return "Background Refresh"
    case .spotlight: return "Spotlight Importer"
    case .quicklook: return "Quick Look Extension"
    case .unknown: return "Unknown"
    }
  }

  /// Whether this item type should be included in the scan results.
  /// Developer entries are just grouping containers.
  /// Legacy agents/daemons are already handled by LaunchdScanner.
  /// Spotlight/QuickLook are extensions, not background items.
  var isRelevant: Bool {
    switch self {
    case .app, .loginItem, .agent, .backgroundRefresh:
      return true
    case .developer, .legacyAgent, .legacyDaemon, .spotlight, .quicklook, .unknown:
      return false
    }
  }
}

/// Parsed disposition from the `Disposition:` field.
struct BTMDisposition: Equatable {
  let enabled: Bool
  let allowed: Bool
  let notified: Bool

  /// Parse from e.g. "[enabled, allowed, notified] (0xb)".
  init(rawField: String) {
    let lower = rawField.lowercased()
    // The first word after '[' is enabled/disabled.
    enabled = lower.contains("enabled") && !lower.hasPrefix("[disabled")
    // Check if "disallowed" appears (user blocked it in System Settings).
    allowed = !lower.contains("disallowed")
    notified = lower.contains("notified") && !lower.contains("not notified")
  }

  init(enabled: Bool, allowed: Bool, notified: Bool) {
    self.enabled = enabled
    self.allowed = allowed
    self.notified = notified
  }
}

/// An intermediate record parsed from a single `sfltool dumpbtm` item block.
struct BTMRecord: Equatable {
  let uuid: String
  let name: String
  let developerName: String?
  let teamIdentifier: String?
  let type: BTMItemType
  let disposition: BTMDisposition
  let identifier: String
  let url: String?
  let executablePath: String?
  let bundleIdentifier: String?
  let parentIdentifier: String?
  let embeddedItemIdentifiers: [String]
  let uid: Int
}

// MARK: - Scanner

struct BTMScanner {
  private let commandRunner: CommandRunning

  /// `sfltool dumpbtm` requires root.  When nil, the scan is skipped
  /// entirely to avoid triggering a macOS password prompt.
  var privilegedRunner: CommandRunning?

  init(
    commandRunner: CommandRunning = ProcessCommandRunner(),
    privilegedRunner: CommandRunning? = nil
  ) {
    self.commandRunner = commandRunner
    self.privilegedRunner = privilegedRunner
  }

  func scan() -> [StartupItem] {
    guard FileManager.default.fileExists(atPath: "/usr/bin/sfltool") else {
      NSLog("[BTMScanner] sfltool not found — skipping")
      return []
    }

    // sfltool dumpbtm needs root.  If we don't have a privileged runner
    // yet, skip to avoid a password prompt on every refresh.
    guard let runner = privilegedRunner else {
      NSLog("[BTMScanner] No privileged runner — skipping (will scan after auth)")
      return []
    }

    let result: CommandExecutionResult
    do {
      result = try runner.run(executable: "/usr/bin/sfltool", arguments: ["dumpbtm"])
    } catch {
      NSLog("[BTMScanner] sfltool threw: %@", "\(error)")
      return []
    }

    guard result.exitCode == 0 else {
      NSLog("[BTMScanner] sfltool exit=%d", result.exitCode)
      return []
    }

    NSLog("[BTMScanner] sfltool returned %d bytes", result.standardOutput.count)
    return itemsFromOutput(result.standardOutput)
  }

  /// Parse the full sfltool dumpbtm output into StartupItems.
  /// This is internal so tests can call it directly.
  func itemsFromOutput(_ output: String) -> [StartupItem] {
    let records = Self.parseRecords(from: output)
    NSLog("[BTMScanner] Parsed %d total records", records.count)

    let relevant = records.filter { $0.type.isRelevant }
    NSLog("[BTMScanner] %d relevant records after filtering", relevant.count)

    var items: [StartupItem] = []
    var seen: Set<String> = []

    for record in relevant {
      let item = startupItem(from: record)
      // Deduplicate by ID — the same identifier can appear in
      // multiple UID sections.
      if seen.insert(item.id).inserted {
        items.append(item)
      }
    }

    NSLog("[BTMScanner] %d unique items", items.count)
    return items
  }

  // MARK: - Parsing

  /// Parse the full output into BTMRecord values, across all UID sections.
  static func parseRecords(from output: String) -> [BTMRecord] {
    let lines = output.components(separatedBy: "\n")
    var records: [BTMRecord] = []
    var currentUID: Int = -1

    // Identify UID section headers: "Records for UID 501 : ..."
    let uidPattern = try! NSRegularExpression(
      pattern: #"Records for UID\s+(-?\d+)"#
    )

    // Collect ranges of individual item blocks (between "#N:" markers).
    var currentBlockLines: [String] = []
    var inItemBlock = false

    for line in lines {
      // Check for UID header.
      let nsLine = line as NSString
      if let match = uidPattern.firstMatch(
        in: line, range: NSRange(location: 0, length: nsLine.length)
      ) {
        // Flush any pending block.
        if inItemBlock, !currentBlockLines.isEmpty {
          if let record = parseRecord(from: currentBlockLines, uid: currentUID) {
            records.append(record)
          }
          currentBlockLines = []
          inItemBlock = false
        }
        let uidRange = Range(match.range(at: 1), in: line)!
        currentUID = Int(line[uidRange]) ?? -1
        continue
      }

      // Check for item marker: " #N:"
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.range(of: #"^#\d+:$"#, options: .regularExpression) != nil {
        // Flush previous block.
        if inItemBlock, !currentBlockLines.isEmpty {
          if let record = parseRecord(from: currentBlockLines, uid: currentUID) {
            records.append(record)
          }
        }
        currentBlockLines = []
        inItemBlock = true
        continue
      }

      if inItemBlock {
        currentBlockLines.append(line)
      }
    }

    // Flush last block.
    if inItemBlock, !currentBlockLines.isEmpty {
      if let record = parseRecord(from: currentBlockLines, uid: currentUID) {
        records.append(record)
      }
    }

    return records
  }

  /// Parse a single item block (lines between #N markers) into a BTMRecord.
  static func parseRecord(from lines: [String], uid: Int) -> BTMRecord? {
    var fields: [String: String] = [:]
    var embeddedItems: [String] = []
    var inEmbedded = false

    for line in lines {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty { continue }

      // Check for "Embedded Item Identifiers:" section.
      if trimmed.hasPrefix("Embedded Item Identifiers:") {
        inEmbedded = true
        continue
      }

      // Lines in the embedded section look like: "#1: 16.com.example.foo"
      if inEmbedded {
        if let colonIdx = trimmed.firstIndex(of: ":"),
          trimmed.hasPrefix("#")
        {
          let value = String(trimmed[trimmed.index(after: colonIdx)...])
            .trimmingCharacters(in: .whitespaces)
          if !value.isEmpty {
            embeddedItems.append(value)
          }
          continue
        }
        // No longer in embedded section if the line doesn't match.
        inEmbedded = false
      }

      // Parse "Key: Value" pairs.  The key is right-padded with spaces,
      // followed by ": " and the value.
      if let colonRange = trimmed.range(of: ": ") {
        let key = String(trimmed[trimmed.startIndex..<colonRange.lowerBound])
          .trimmingCharacters(in: .whitespaces)
        let value = String(trimmed[colonRange.upperBound...])
          .trimmingCharacters(in: .whitespaces)
        if !key.isEmpty {
          fields[key] = value
        }
      }
    }

    guard let identifier = fields["Identifier"], !identifier.isEmpty else {
      return nil
    }

    let name = fields["Name"] ?? identifier
    let typeRaw = fields["Type"] ?? "unknown"
    let dispositionRaw = fields["Disposition"] ?? ""

    return BTMRecord(
      uuid: fields["UUID"] ?? "",
      name: name == "(null)" ? identifier : name,
      developerName: nilIfNull(fields["Developer Name"]),
      teamIdentifier: nilIfNull(fields["Team Identifier"]),
      type: BTMItemType(rawField: typeRaw),
      disposition: BTMDisposition(rawField: dispositionRaw),
      identifier: identifier,
      url: nilIfNull(fields["URL"]),
      executablePath: nilIfNull(fields["Executable Path"]),
      bundleIdentifier: nilIfNull(fields["Bundle Identifier"]),
      parentIdentifier: nilIfNull(fields["Parent Identifier"]),
      embeddedItemIdentifiers: embeddedItems,
      uid: uid
    )
  }

  // MARK: - Conversion to StartupItem

  private func startupItem(from record: BTMRecord) -> StartupItem {
    let status: StartupItemStatus
    if record.disposition.enabled && record.disposition.allowed {
      status = .enabled
    } else if record.disposition.enabled && !record.disposition.allowed {
      // User blocked it in System Settings — effectively disabled.
      status = .disabled
    } else {
      status = .disabled
    }

    // Build the program path from available info.
    let program =
      record.executablePath
      ?? record.url.flatMap { Self.pathFromFileURL($0) }
      ?? record.bundleIdentifier
      ?? "<managed-by-system>"

    // Use the bundle identifier or strip the numeric prefix from the
    // BTM identifier (e.g. "2.com.example.app" → "com.example.app").
    let label =
      record.bundleIdentifier
      ?? Self.stripNumericPrefix(record.identifier)

    let sourcePath = record.url ?? "<background-task-registry>"

    var info: [String: String] = [
      "BTM Type": record.type.displayName,
      "BTM Identifier": record.identifier,
    ]
    if let dev = record.developerName {
      info["Developer"] = dev
    }
    if let team = record.teamIdentifier {
      info["Team ID"] = team
    }
    if let parent = record.parentIdentifier {
      info["Parent"] = parent
    }
    if let bundle = record.bundleIdentifier {
      info["Bundle ID"] = bundle
    }
    if let exec = record.executablePath {
      info["Executable"] = exec
    }
    if record.disposition.enabled && !record.disposition.allowed {
      info["Disallowed"] = "Blocked by user in System Settings"
    }

    return StartupItem(
      label: label,
      program: program,
      programArguments: [],
      runAtLoad: record.type == .loginItem || record.type == .app,
      keepAliveDescription: nil,
      plistDisabledFlag: nil,
      sourcePath: sourcePath,
      source: .backgroundTask,
      domain: .unknown,
      status: status,
      requiresAdmin: false,
      readOnlyReason: "Managed by BackgroundTaskManagement. Enable Power Mode in Settings to edit.",
      rawPlistXML: nil,
      additionalInfo: info
    )
  }

  // MARK: - Helpers

  private static func nilIfNull(_ value: String?) -> String? {
    guard let value, value != "(null)" else { return nil }
    return value
  }

  /// Convert "file:///Applications/Foo.app/" to "/Applications/Foo.app".
  static func pathFromFileURL(_ urlString: String) -> String? {
    guard urlString.hasPrefix("file://") else { return nil }
    if let url = URL(string: urlString) {
      return url.path
    }
    // Fallback: strip the "file://" prefix.
    let stripped = String(urlString.dropFirst("file://".count))
    return stripped.removingPercentEncoding ?? stripped
  }

  /// Strip numeric prefix from BTM identifiers:
  /// "2.com.example.app" → "com.example.app"
  /// "16.com.example.helper" → "com.example.helper"
  static func stripNumericPrefix(_ identifier: String) -> String {
    guard let dotIndex = identifier.firstIndex(of: "."),
      identifier[identifier.startIndex..<dotIndex]
        .allSatisfy(\.isNumber)
    else {
      return identifier
    }
    return String(identifier[identifier.index(after: dotIndex)...])
  }
}
