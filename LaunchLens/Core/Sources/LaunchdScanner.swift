import Foundation

struct LaunchdLocation: Hashable {
  let directory: String
  let source: StartupItemSource
  let domain: StartupItemDomain
  let requiresAdmin: Bool
}

struct LaunchdScanner {
  private let fileManager: FileManager
  private let plistReader: PlistReader
  private let launchctlService: LaunchctlService
  private let commandRunner: CommandRunning
  private let homeDirectory: String
  /// Optional privileged runner for reading system-domain state (needs root).
  var privilegedRunner: CommandRunning?

  init(
    fileManager: FileManager = .default,
    plistReader: PlistReader = PlistReader(),
    launchctlService: LaunchctlService = LaunchctlService(),
    commandRunner: CommandRunning = ProcessCommandRunner(),
    homeDirectory: String = NSHomeDirectory(),
    privilegedRunner: CommandRunning? = nil
  ) {
    self.fileManager = fileManager
    self.plistReader = plistReader
    self.launchctlService = launchctlService
    self.commandRunner = commandRunner
    self.homeDirectory = homeDirectory
    self.privilegedRunner = privilegedRunner
  }

  func scan() -> [StartupItem] {
    let locations = Self.defaultLocations(homeDirectory: homeDirectory)
    let userDisabledMap = launchctlService.disabledMap(for: .guiUser)

    // System domain needs root to read.  Use the privileged runner if
    // available (the auth session is already open, no extra prompt).
    let systemRunner = privilegedRunner ?? ProcessCommandRunner()
    let systemDisabledMap = launchctlService.disabledMap(for: .system, commandRunner: systemRunner)
    NSLog(
      "[Scanner] systemDisabledMap has %d entries (privileged=%@)",
      systemDisabledMap.count,
      privilegedRunner != nil ? "YES" : "NO")

    var items: [StartupItem] = []

    for location in locations {
      guard directoryExists(location.directory) else {
        continue
      }

      let filePaths = plistFiles(in: location.directory)
      for filePath in filePaths {
        let disabledMap = location.domain == .system ? systemDisabledMap : userDisabledMap
        let item = buildItem(from: filePath, location: location, disabledMap: disabledMap)
        items.append(item)
      }
    }

    return items.sorted {
      if $0.source.rawValue == $1.source.rawValue {
        return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
      }
      return $0.source.rawValue < $1.source.rawValue
    }
  }

  static func defaultLocations(homeDirectory: String = NSHomeDirectory()) -> [LaunchdLocation] {
    [
      LaunchdLocation(
        directory: "\(homeDirectory)/Library/LaunchAgents",
        source: .userLaunchAgent,
        domain: .guiUser,
        requiresAdmin: false
      ),
      LaunchdLocation(
        directory: "/Library/LaunchAgents",
        source: .localLaunchAgent,
        domain: .guiUser,
        requiresAdmin: true
      ),
      LaunchdLocation(
        directory: "/Library/LaunchDaemons",
        source: .localLaunchDaemon,
        domain: .system,
        requiresAdmin: true
      ),
    ]
  }

  static func classify(path: String, homeDirectory: String = NSHomeDirectory()) -> LaunchdLocation?
  {
    defaultLocations(homeDirectory: homeDirectory).first { path.hasPrefix($0.directory) }
  }

  private func directoryExists(_ path: String) -> Bool {
    var isDirectory: ObjCBool = false
    guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else {
      return false
    }
    return isDirectory.boolValue
  }

  private func plistFiles(in directory: String) -> [String] {
    guard let entries = try? fileManager.contentsOfDirectory(atPath: directory) else {
      return []
    }
    return
      entries
      .filter { $0.hasSuffix(".plist") }
      .sorted()
      .map { "\(directory)/\($0)" }
  }

  private func buildItem(
    from filePath: String,
    location: LaunchdLocation,
    disabledMap: [String: Bool]
  ) -> StartupItem {
    let fallbackLabel = URL(fileURLWithPath: filePath).deletingPathExtension().lastPathComponent

    do {
      let parsed = try plistReader.readLaunchdPlist(at: filePath)
      let label = parsed.label ?? fallbackLabel
      let isDisabled = disabledMap[label] ?? parsed.plistDisabledFlag ?? false
      var additionalInfo = parsed.additionalInfo
      additionalInfo.merge(
        fileOwnershipInfo(for: filePath), uniquingKeysWith: { first, _ in first })
      if let signatureHint = codeSignatureHint(programPath: parsed.program) {
        additionalInfo["CodeSignatureHint"] = signatureHint
      }

      return StartupItem(
        label: label,
        program: parsed.program,
        programArguments: parsed.programArguments,
        runAtLoad: parsed.runAtLoad,
        keepAliveDescription: parsed.keepAliveDescription,
        plistDisabledFlag: parsed.plistDisabledFlag,
        sourcePath: filePath,
        source: location.source,
        domain: location.domain,
        status: isDisabled ? .disabled : .enabled,
        requiresAdmin: location.requiresAdmin,
        readOnlyReason: nil,
        rawPlistXML: parsed.rawPlistXML,
        additionalInfo: additionalInfo
      )
    } catch {
      return StartupItem(
        label: fallbackLabel,
        program: "<parse-error>",
        programArguments: [],
        runAtLoad: false,
        keepAliveDescription: nil,
        plistDisabledFlag: nil,
        sourcePath: filePath,
        source: location.source,
        domain: location.domain,
        status: .unknown,
        requiresAdmin: location.requiresAdmin,
        readOnlyReason: "Failed to parse plist: \(error.localizedDescription)",
        rawPlistXML: nil,
        additionalInfo: [:]
      )
    }
  }

  private func fileOwnershipInfo(for filePath: String) -> [String: String] {
    guard let attributes = try? fileManager.attributesOfItem(atPath: filePath) else {
      return [:]
    }

    var info: [String: String] = [:]
    if let owner = attributes[.ownerAccountName] as? String {
      info["Owner"] = owner
    }
    if let group = attributes[.groupOwnerAccountName] as? String {
      info["Group"] = group
    }
    if let permissions = attributes[.posixPermissions] as? NSNumber {
      let value = permissions.intValue
      info["Permissions"] = String(format: "0%o", value)
    }
    return info
  }

  private func codeSignatureHint(programPath: String) -> String? {
    guard programPath.hasPrefix("/"), fileManager.fileExists(atPath: programPath) else {
      return nil
    }

    guard
      let result = try? commandRunner.run(
        executable: "/usr/bin/codesign",
        arguments: ["-dv", "--verbose=2", programPath]
      )
    else {
      return "Unavailable"
    }

    let output = result.standardError + "\n" + result.standardOutput
    let lines = output.split(separator: "\n").map(String.init)
    let authorityLine = lines.first(where: { $0.hasPrefix("Authority=") })
    if let authorityLine {
      return authorityLine.replacingOccurrences(of: "Authority=", with: "")
    }

    if result.exitCode == 0 {
      return "Signed"
    }
    return "Unsigned or unavailable"
  }
}
