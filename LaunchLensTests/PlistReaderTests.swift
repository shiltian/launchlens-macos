import XCTest

@testable import LaunchLens

final class PlistReaderTests: XCTestCase {
  func testReadLaunchdPlistNormalizesFields() throws {
    let plist = """
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
          <key>Label</key>
          <string>com.example.agent</string>
          <key>ProgramArguments</key>
          <array>
              <string>/usr/bin/echo</string>
              <string>hello</string>
          </array>
          <key>RunAtLoad</key>
          <true/>
          <key>KeepAlive</key>
          <true/>
          <key>Disabled</key>
          <false/>
          <key>StartInterval</key>
          <integer>120</integer>
      </dict>
      </plist>
      """

    let fileURL = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("plist-reader-test-\(UUID().uuidString).plist")
    try plist.data(using: .utf8)?.write(to: fileURL)
    defer { try? FileManager.default.removeItem(at: fileURL) }

    let parsed = try PlistReader().readLaunchdPlist(at: fileURL.path)

    XCTAssertEqual(parsed.label, "com.example.agent")
    XCTAssertEqual(parsed.program, "/usr/bin/echo")
    XCTAssertEqual(parsed.programArguments, ["/usr/bin/echo", "hello"])
    XCTAssertEqual(parsed.runAtLoad, true)
    XCTAssertEqual(parsed.keepAliveDescription, "true")
    XCTAssertEqual(parsed.plistDisabledFlag, false)
    XCTAssertEqual(parsed.additionalInfo["StartInterval"], "120")
    XCTAssertTrue(parsed.rawPlistXML.contains("<key>Label</key>"))
  }
}
