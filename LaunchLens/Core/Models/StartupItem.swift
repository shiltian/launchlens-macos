import Foundation

enum StartupItemSource: String, Codable, CaseIterable, Hashable {
  case userLaunchAgent
  case localLaunchAgent
  case localLaunchDaemon
  case backgroundTask

  var displayName: String {
    switch self {
    case .userLaunchAgent:
      return "User LaunchAgent"
    case .localLaunchAgent:
      return "Local LaunchAgent"
    case .localLaunchDaemon:
      return "Local LaunchDaemon"
    case .backgroundTask:
      return "Background Item"
    }
  }
}

enum StartupItemDomain: String, Codable, Hashable {
  case guiUser
  case system
  case unknown
}

enum StartupItemStatus: String, Codable, Hashable {
  case enabled
  case disabled
  case readOnly
  case unknown
}

struct StartupItem: Identifiable, Codable, Hashable {
  let id: String
  let label: String
  let program: String
  let programArguments: [String]
  let runAtLoad: Bool
  let keepAliveDescription: String?
  let plistDisabledFlag: Bool?
  let sourcePath: String
  let source: StartupItemSource
  let domain: StartupItemDomain
  let status: StartupItemStatus
  let requiresAdmin: Bool
  let readOnlyReason: String?
  let rawPlistXML: String?
  let additionalInfo: [String: String]

  /// When `true`, the item is treated as editable regardless of its
  /// source or read-only status.  Set by the view model when Power Mode
  /// is enabled.
  var forceEditable: Bool = false

  init(
    label: String,
    program: String,
    programArguments: [String],
    runAtLoad: Bool,
    keepAliveDescription: String?,
    plistDisabledFlag: Bool?,
    sourcePath: String,
    source: StartupItemSource,
    domain: StartupItemDomain,
    status: StartupItemStatus,
    requiresAdmin: Bool,
    readOnlyReason: String?,
    rawPlistXML: String?,
    additionalInfo: [String: String],
    forceEditable: Bool = false
  ) {
    self.label = label
    self.program = program
    self.programArguments = programArguments
    self.runAtLoad = runAtLoad
    self.keepAliveDescription = keepAliveDescription
    self.plistDisabledFlag = plistDisabledFlag
    self.sourcePath = sourcePath
    self.source = source
    self.domain = domain
    self.status = status
    self.requiresAdmin = requiresAdmin
    self.readOnlyReason = readOnlyReason
    self.rawPlistXML = rawPlistXML
    self.additionalInfo = additionalInfo
    self.forceEditable = forceEditable
    self.id = StartupItem.makeID(label: label, sourcePath: sourcePath, source: source)
  }

  var isEditable: Bool {
    if forceEditable { return true }
    return status != .readOnly && source != .backgroundTask && readOnlyReason == nil
  }

  var isEnabled: Bool {
    status == .enabled
  }

  /// Return a copy with a different status (all other fields unchanged).
  func withStatus(_ newStatus: StartupItemStatus) -> StartupItem {
    var copy = StartupItem(
      label: label,
      program: program,
      programArguments: programArguments,
      runAtLoad: runAtLoad,
      keepAliveDescription: keepAliveDescription,
      plistDisabledFlag: plistDisabledFlag,
      sourcePath: sourcePath,
      source: source,
      domain: domain,
      status: newStatus,
      requiresAdmin: requiresAdmin,
      readOnlyReason: readOnlyReason,
      rawPlistXML: rawPlistXML,
      additionalInfo: additionalInfo
    )
    copy.forceEditable = forceEditable
    return copy
  }

  /// Return a copy with `forceEditable` set.
  func withForceEditable(_ flag: Bool) -> StartupItem {
    var copy = self
    copy.forceEditable = flag
    return copy
  }

  static func makeID(label: String, sourcePath: String, source: StartupItemSource) -> String {
    "\(source.rawValue)::\(sourcePath)::\(label)"
  }
}
