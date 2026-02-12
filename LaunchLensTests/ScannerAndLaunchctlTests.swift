import XCTest

@testable import LaunchLens

final class ScannerAndLaunchctlTests: XCTestCase {
  func testLaunchdPathClassification() {
    let home = "/Users/tester"

    let userPath = "/Users/tester/Library/LaunchAgents/com.example.user.plist"
    let localAgentPath = "/Library/LaunchAgents/com.example.local.plist"
    let daemonPath = "/Library/LaunchDaemons/com.example.daemon.plist"

    XCTAssertEqual(
      LaunchdScanner.classify(path: userPath, homeDirectory: home)?.source,
      .userLaunchAgent
    )
    XCTAssertEqual(
      LaunchdScanner.classify(path: localAgentPath, homeDirectory: home)?.source,
      .localLaunchAgent
    )
    XCTAssertEqual(
      LaunchdScanner.classify(path: daemonPath, homeDirectory: home)?.source,
      .localLaunchDaemon
    )
    XCTAssertNil(LaunchdScanner.classify(path: "/tmp/random.plist", homeDirectory: home))
  }

  func testParseDisabledMapHandlesQuotedAndBareLabels() {
    let output = """
      "com.example.first" => true
      com.example.second => false
      "com.example.third" => true;
      """

    let parsed = LaunchctlService.parseDisabledMap(from: output)
    XCTAssertEqual(parsed["com.example.first"], true)
    XCTAssertEqual(parsed["com.example.second"], false)
    XCTAssertEqual(parsed["com.example.third"], true)
  }

  func testParseDisabledMapHandlesEnabledDisabledValues() {
    // Newer macOS versions use "enabled"/"disabled" instead of "true"/"false".
    let output = """
      disabled services = {
          "com.example.active" => enabled
          "com.example.stopped" => disabled
          "com.example.also-active" => enabled
      }
      """

    let parsed = LaunchctlService.parseDisabledMap(from: output)
    XCTAssertEqual(parsed["com.example.active"], false)
    XCTAssertEqual(parsed["com.example.stopped"], true)
    XCTAssertEqual(parsed["com.example.also-active"], false)
    XCTAssertEqual(parsed.count, 3)
  }

  func testDisableCommandForSystemItemRequiresAdmin() throws {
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

    let command = try LaunchctlService(uid: 501).disableCommand(for: item)
    // Single command, not two.
    XCTAssertTrue(command.requiresAdmin)
    XCTAssertEqual(command.arguments, ["disable", "system/com.example.daemon"])
  }

  func testRemoveScriptContainsAllSteps() throws {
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

    let script = try LaunchctlService(uid: 501).removeScript(for: item)
    XCTAssertTrue(script.contains("bootout"))
    XCTAssertTrue(script.contains("disable"))
    XCTAssertTrue(script.contains("rm"))
    XCTAssertTrue(script.contains(item.sourcePath))
  }
}
