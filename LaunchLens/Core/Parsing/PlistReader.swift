import Foundation

struct ParsedLaunchdPlist: Hashable {
  let label: String?
  let program: String
  let programArguments: [String]
  let runAtLoad: Bool
  let keepAliveDescription: String?
  let plistDisabledFlag: Bool?
  let rawPlistXML: String
  let additionalInfo: [String: String]
}

enum PlistReaderError: LocalizedError {
  case invalidRootObject

  var errorDescription: String? {
    switch self {
    case .invalidRootObject:
      return "The plist root object is not a dictionary."
    }
  }
}

struct PlistReader {
  func readLaunchdPlist(at path: String) throws -> ParsedLaunchdPlist {
    let url = URL(fileURLWithPath: path)
    let data = try Data(contentsOf: url)
    let object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)

    guard let root = object as? [String: Any] else {
      throw PlistReaderError.invalidRootObject
    }

    let label = root["Label"] as? String
    let program = extractProgram(from: root)
    let programArguments = root["ProgramArguments"] as? [String] ?? []
    let runAtLoad = root["RunAtLoad"] as? Bool ?? false
    let keepAliveDescription = extractKeepAlive(from: root["KeepAlive"])
    let plistDisabledFlag = root["Disabled"] as? Bool
    let rawPlistXML = String(data: data, encoding: .utf8) ?? ""

    var additionalInfo: [String: String] = [:]
    let keyMap: [String: String] = [
      "UserName": "User",
      "WorkingDirectory": "WorkingDirectory",
      "StartInterval": "StartInterval",
      "StartCalendarInterval": "StartCalendarInterval",
      "StandardOutPath": "StdOutPath",
      "StandardErrorPath": "StdErrPath",
      "ProcessType": "ProcessType",
    ]

    for (key, destination) in keyMap {
      if let value = root[key] {
        additionalInfo[destination] = describe(value: value)
      }
    }

    return ParsedLaunchdPlist(
      label: label,
      program: program,
      programArguments: programArguments,
      runAtLoad: runAtLoad,
      keepAliveDescription: keepAliveDescription,
      plistDisabledFlag: plistDisabledFlag,
      rawPlistXML: rawPlistXML,
      additionalInfo: additionalInfo
    )
  }

  private func extractProgram(from root: [String: Any]) -> String {
    if let direct = root["Program"] as? String, !direct.isEmpty {
      return direct
    }

    if let args = root["ProgramArguments"] as? [String], let first = args.first {
      return first
    }

    return "<not-set>"
  }

  private func extractKeepAlive(from rawValue: Any?) -> String? {
    guard let rawValue else {
      return nil
    }

    if let boolValue = rawValue as? Bool {
      return boolValue ? "true" : "false"
    }

    if let dictValue = rawValue as? [String: Any] {
      return describe(value: dictValue)
    }

    return String(describing: rawValue)
  }

  private func describe(value: Any) -> String {
    if let stringValue = value as? String {
      return stringValue
    }

    if let boolValue = value as? Bool {
      return boolValue ? "true" : "false"
    }

    if let intValue = value as? Int {
      return String(intValue)
    }

    if let doubleValue = value as? Double {
      return String(doubleValue)
    }

    if let dateValue = value as? Date {
      return ISO8601DateFormatter().string(from: dateValue)
    }

    if let arrayValue = value as? [Any] {
      let rendered = arrayValue.map(describe(value:)).joined(separator: ", ")
      return "[\(rendered)]"
    }

    if let dictValue = value as? [String: Any] {
      let rendered = dictValue
        .keys
        .sorted()
        .map { "\($0): \(describe(value: dictValue[$0] ?? ""))" }
        .joined(separator: ", ")
      return "{\(rendered)}"
    }

    return String(describing: value)
  }
}
