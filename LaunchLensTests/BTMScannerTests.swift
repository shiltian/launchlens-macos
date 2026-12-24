import XCTest

@testable import LaunchLens

// MARK: - Sanitized sfltool dumpbtm sample output

/// A complete multi-UID dump covering every record type:
///   developer, legacy agent, legacy daemon, app (enabled/disabled),
///   login item (enabled/disabled), agent, background app refresh,
///   spotlight, quicklook, and an app with embedded items.
private let sampleDumpOutput = """
  ========================
   Records for UID -2 : FFFFEEEE-DDDD-CCCC-BBBB-AAAAFFFFFFFE
  ========================

   ServiceManagement migrated: true
   LaunchServices registered: false

   Items:

   #1:
                   UUID: AAAA1111-2222-3333-4444-555566660001
                   Name: (null)
         Developer Name: (null)
                   Type: developer (0x20)
                  Flags: [  ] (0)
            Disposition: [disabled, allowed, not notified] (0x2)
             Identifier: Unknown Developer
                    URL: (null)
             Generation: 1

   #2:
                   UUID: AAAA1111-2222-3333-4444-555566660002
                   Name: ExampleAgent
         Developer Name: Example Corp
        Team Identifier: ABCDEF1234
                   Type: legacy agent (0x10008)
                  Flags: [ legacy ] (0x1)
            Disposition: [enabled, allowed, notified] (0xb)
             Identifier: 8.com.example.agent
                    URL: file:///Library/LaunchAgents/com.example.agent.plist
        Executable Path: /Applications/Example.app/Contents/MacOS/ExampleAgent
             Generation: 1
      Parent Identifier: Example Corp

   #3:
                   UUID: AAAA1111-2222-3333-4444-555566660003
                   Name: com.example.helper
         Developer Name: Example Corp
        Team Identifier: ABCDEF1234
                   Type: legacy daemon (0x10010)
                  Flags: [ legacy ] (0x1)
            Disposition: [enabled, allowed, notified] (0xb)
             Identifier: 16.com.example.helper
                    URL: file:///Library/LaunchDaemons/com.example.helper.plist
        Executable Path: /Library/PrivilegedHelperTools/com.example.helper
             Generation: 1
      Parent Identifier: Example Corp

   #4:
                   UUID: AAAA1111-2222-3333-4444-555566660004
                   Name: Example Corp
         Developer Name: Example Corp
                   Type: developer (0x20)
                  Flags: [  ] (0)
            Disposition: [disabled, allowed, not notified] (0x2)
             Identifier: Example Corp
                    URL: (null)
             Generation: 2
    Embedded Item Identifiers:
      #1: 16.com.example.helper


  ========================
   Records for UID 501 : 12345678-ABCD-EF01-2345-67890ABCDEF0
  ========================

   ServiceManagement migrated: true
   LaunchServices registered: true

   Items:

   #1:
                   UUID: BBBB1111-2222-3333-4444-555566660001
                   Name: (null)
         Developer Name: (null)
                   Type: developer (0x20)
                  Flags: [  ] (0)
            Disposition: [disabled, allowed, not notified] (0x2)
             Identifier: Unknown Developer
                    URL: (null)
             Generation: 1

   #2:
                   UUID: BBBB1111-2222-3333-4444-555566660002
                   Name: SampleApp
         Developer Name: (null)
        Team Identifier: XYZ1234567
                   Type: app (0x2)
                  Flags: [  ] (0)
            Disposition: [enabled, allowed, notified] (0xb)
             Identifier: 2.com.example.sampleapp
                    URL: file:///Applications/SampleApp.app/
             Generation: 5
      Bundle Identifier: com.example.sampleapp

   #3:
                   UUID: BBBB1111-2222-3333-4444-555566660003
                   Name: InactiveApp
         Developer Name: (null)
        Team Identifier: ABC9876543
                   Type: app (0x2)
                  Flags: [ sandboxed ] (0x40)
            Disposition: [disabled, allowed, not notified] (0x2)
             Identifier: 2.com.example.inactiveapp
                    URL: file:///Applications/InactiveApp.app/
             Generation: 1
      Bundle Identifier: com.example.inactiveapp

   #4:
                   UUID: BBBB1111-2222-3333-4444-555566660004
                   Name: SampleLoginHelper
         Developer Name: Example Corp
        Team Identifier: XYZ1234567
                   Type: login item (0x4)
                  Flags: [  ] (0)
            Disposition: [enabled, allowed, notified] (0xb)
             Identifier: 4.com.example.sampleapp.loginhelper
                    URL: Contents/Library/LoginItems/SampleLoginHelper.app
             Generation: 10
      Bundle Identifier: com.example.sampleapp.loginhelper
      Parent Identifier: 2.com.example.sampleapp

   #5:
                   UUID: BBBB1111-2222-3333-4444-555566660005
                   Name: DisabledLoginHelper
         Developer Name: (null)
                   Type: login item (0x4)
                  Flags: [ sandboxed ] (0x40)
            Disposition: [disabled, allowed, notified] (0xa)
             Identifier: 4.com.example.disabledhelper
                    URL: Contents/Library/LoginItems/DisabledLoginHelper.app
             Generation: 2
      Bundle Identifier: com.example.disabledhelper
      Parent Identifier: 2.com.example.parentapp

   #6:
                   UUID: BBBB1111-2222-3333-4444-555566660006
                   Name: SampleXPCService
         Developer Name: (null)
        Team Identifier: XYZ1234567
                   Type: agent (0x8)
                  Flags: [  ] (0)
            Disposition: [enabled, disallowed, notified] (0x9)
             Identifier: 8.com.example.sampleapp.xpc
                    URL: Contents/Library/LaunchAgents/com.example.sampleapp.xpc.plist
        Executable Path: Contents/Resources/SampleXPCService
             Generation: 2
      Parent Identifier: 2.com.example.sampleapp

   #7:
                   UUID: BBBB1111-2222-3333-4444-555566660007
                   Name: SampleApp - background app refresh
         Developer Name: (null)
                   Type: background app refresh (0x1000)
                  Flags: [  ] (0)
            Disposition: [enabled, disallowed, not notified] (0x1)
             Identifier: 4096.com.example.sampleapp
                    URL: (null)
             Generation: 1
      Parent Identifier: 2.com.example.sampleapp

   #8:
                   UUID: BBBB1111-2222-3333-4444-555566660008
                   Name: ContainerApp
         Developer Name: (null)
        Team Identifier: QRS1234567
                   Type: app (0x2)
                  Flags: [  ] (0)
            Disposition: [disabled, allowed, notified] (0xa)
             Identifier: 2.com.example.containerapp
                    URL: file:///Applications/ContainerApp.app/
             Generation: 3
      Bundle Identifier: com.example.containerapp
    Embedded Item Identifiers:
      #1: 16.com.example.containerapp.helper
      #2: 8.com.example.containerapp.agent

   #9:
                   UUID: BBBB1111-2222-3333-4444-555566660009
                   Name: sample.mdimporter
         Developer Name: (null)
        Team Identifier: XYZ1234567
                   Type: spotlight (0x40)
                  Flags: [  ] (0)
            Disposition: [enabled, allowed, notified] (0xb)
             Identifier: 64.com.example.sampleapp.mdimporter
                    URL: Contents/Library/Spotlight/sample.mdimporter
             Generation: 1
      Bundle Identifier: com.example.sampleapp.mdimporter
      Parent Identifier: 2.com.example.sampleapp

   #10:
                   UUID: BBBB1111-2222-3333-4444-55556666000A
                   Name: SampleQuicklook.appex
         Developer Name: (null)
        Team Identifier: XYZ1234567
                   Type: quicklook (0x800)
                  Flags: [ sandboxed ] (0x40)
            Disposition: [enabled, allowed, notified] (0xb)
             Identifier: 2048.com.example.sampleapp.qlx
                    URL: Contents/PlugIns/SampleQuicklook.appex
             Generation: 1
      Bundle Identifier: com.example.sampleapp.qlx
      Parent Identifier: 2.com.example.sampleapp

   #11:
                   UUID: BBBB1111-2222-3333-4444-55556666000B
                   Name: ExampleAgent
         Developer Name: Example Corp
        Team Identifier: ABCDEF1234
                   Type: legacy agent (0x10008)
                  Flags: [ legacy ] (0x1)
            Disposition: [enabled, disallowed, notified] (0x9)
             Identifier: 8.com.example.agent
                    URL: file:///Library/LaunchAgents/com.example.agent.plist
        Executable Path: /Applications/Example.app/Contents/MacOS/ExampleAgent
             Generation: 3
      Parent Identifier: Example Corp


  """

// MARK: - Tests

final class BTMScannerTests: XCTestCase {

  // MARK: - Record Parsing

  func testParseRecordsExtractsAllRecords() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    // UID -2: 4 records (#1–#4)
    // UID 501: 11 records (#1–#11)
    XCTAssertEqual(records.count, 15)
  }

  func testParseRecordsAssignsCorrectUIDs() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let uidMinus2 = records.filter { $0.uid == -2 }
    let uid501 = records.filter { $0.uid == 501 }
    XCTAssertEqual(uidMinus2.count, 4)
    XCTAssertEqual(uid501.count, 11)
  }

  // MARK: - Type Classification

  func testDeveloperTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let devs = records.filter { $0.type == .developer }
    XCTAssertEqual(devs.count, 3)  // 1 in UID -2 (Unknown Dev), 1 in UID -2 (Example Corp), 1 in UID 501
    for dev in devs {
      XCTAssertFalse(dev.type.isRelevant, "developer records should not be relevant")
    }
  }

  func testLegacyAgentTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let agents = records.filter { $0.type == .legacyAgent }
    XCTAssertEqual(agents.count, 2)  // 1 in UID -2, 1 in UID 501
    for agent in agents {
      XCTAssertFalse(agent.type.isRelevant, "legacy agents should not be relevant")
      XCTAssertEqual(agent.identifier, "8.com.example.agent")
    }
  }

  func testLegacyDaemonTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let daemons = records.filter { $0.type == .legacyDaemon }
    XCTAssertEqual(daemons.count, 1)
    XCTAssertFalse(daemons[0].type.isRelevant, "legacy daemons should not be relevant")
    XCTAssertEqual(daemons[0].identifier, "16.com.example.helper")
  }

  func testAppTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let apps = records.filter { $0.type == .app }
    // SampleApp, InactiveApp, ContainerApp
    XCTAssertEqual(apps.count, 3)
    for app in apps {
      XCTAssertTrue(app.type.isRelevant, "app records should be relevant")
    }
  }

  func testLoginItemTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let loginItems = records.filter { $0.type == .loginItem }
    XCTAssertEqual(loginItems.count, 2)  // SampleLoginHelper, DisabledLoginHelper
    for li in loginItems {
      XCTAssertTrue(li.type.isRelevant, "login items should be relevant")
    }
  }

  func testAgentTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let agents = records.filter { $0.type == .agent }
    XCTAssertEqual(agents.count, 1)  // SampleXPCService
    XCTAssertTrue(agents[0].type.isRelevant, "agent records should be relevant")
  }

  func testBackgroundRefreshTypeIsParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let refresh = records.filter { $0.type == .backgroundRefresh }
    XCTAssertEqual(refresh.count, 1)
    XCTAssertTrue(refresh[0].type.isRelevant, "background refresh should be relevant")
    XCTAssertEqual(refresh[0].identifier, "4096.com.example.sampleapp")
  }

  func testSpotlightTypeIsParsedAndFiltered() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let spotlight = records.filter { $0.type == .spotlight }
    XCTAssertEqual(spotlight.count, 1)
    XCTAssertFalse(spotlight[0].type.isRelevant, "spotlight should not be relevant")
  }

  func testQuicklookTypeIsParsedAndFiltered() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    let ql = records.filter { $0.type == .quicklook }
    XCTAssertEqual(ql.count, 1)
    XCTAssertFalse(ql[0].type.isRelevant, "quicklook should not be relevant")
  }

  // MARK: - Disposition Parsing

  func testDispositionEnabledAllowed() {
    let d = BTMDisposition(rawField: "[enabled, allowed, notified] (0xb)")
    XCTAssertTrue(d.enabled)
    XCTAssertTrue(d.allowed)
    XCTAssertTrue(d.notified)
  }

  func testDispositionEnabledDisallowed() {
    let d = BTMDisposition(rawField: "[enabled, disallowed, notified] (0x9)")
    XCTAssertTrue(d.enabled)
    XCTAssertFalse(d.allowed)
    XCTAssertTrue(d.notified)
  }

  func testDispositionDisabledAllowed() {
    let d = BTMDisposition(rawField: "[disabled, allowed, not notified] (0x2)")
    XCTAssertFalse(d.enabled)
    XCTAssertTrue(d.allowed)
    XCTAssertFalse(d.notified)
  }

  func testDispositionDisabledNotified() {
    let d = BTMDisposition(rawField: "[disabled, allowed, notified] (0xa)")
    XCTAssertFalse(d.enabled)
    XCTAssertTrue(d.allowed)
    XCTAssertTrue(d.notified)
  }

  func testDispositionEnabledDisallowedNotNotified() {
    let d = BTMDisposition(rawField: "[enabled, disallowed, not notified] (0x1)")
    XCTAssertTrue(d.enabled)
    XCTAssertFalse(d.allowed)
    XCTAssertFalse(d.notified)
  }

  // MARK: - Field Extraction

  func testRecordFieldsAreParsedCorrectly() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    // Find the SampleApp record from UID 501.
    guard
      let app = records.first(where: {
        $0.identifier == "2.com.example.sampleapp" && $0.uid == 501
      })
    else {
      XCTFail("SampleApp record not found")
      return
    }

    XCTAssertEqual(app.name, "SampleApp")
    XCTAssertNil(app.developerName)  // "(null)" → nil
    XCTAssertEqual(app.teamIdentifier, "XYZ1234567")
    XCTAssertEqual(app.type, .app)
    XCTAssertTrue(app.disposition.enabled)
    XCTAssertTrue(app.disposition.allowed)
    XCTAssertEqual(app.url, "file:///Applications/SampleApp.app/")
    XCTAssertEqual(app.bundleIdentifier, "com.example.sampleapp")
    XCTAssertNil(app.parentIdentifier)  // not present
    XCTAssertTrue(app.embeddedItemIdentifiers.isEmpty)
  }

  func testEmbeddedItemIdentifiersAreParsed() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    guard
      let container = records.first(where: {
        $0.identifier == "2.com.example.containerapp"
      })
    else {
      XCTFail("ContainerApp record not found")
      return
    }

    XCTAssertEqual(container.embeddedItemIdentifiers.count, 2)
    XCTAssertEqual(container.embeddedItemIdentifiers[0], "16.com.example.containerapp.helper")
    XCTAssertEqual(container.embeddedItemIdentifiers[1], "8.com.example.containerapp.agent")
  }

  func testNullFieldsAreNil() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    // Unknown Developer record has Name: (null), Developer Name: (null), URL: (null)
    guard
      let dev = records.first(where: {
        $0.identifier == "Unknown Developer" && $0.uid == -2
      })
    else {
      XCTFail("Unknown Developer record not found")
      return
    }

    // Name falls back to identifier when "(null)".
    XCTAssertEqual(dev.name, "Unknown Developer")
    XCTAssertNil(dev.developerName)
    XCTAssertNil(dev.url)
  }

  func testLoginItemHasParentIdentifier() {
    let records = BTMScanner.parseRecords(from: sampleDumpOutput)
    guard
      let login = records.first(where: {
        $0.identifier == "4.com.example.sampleapp.loginhelper"
      })
    else {
      XCTFail("SampleLoginHelper record not found")
      return
    }

    XCTAssertEqual(login.parentIdentifier, "2.com.example.sampleapp")
    XCTAssertEqual(login.bundleIdentifier, "com.example.sampleapp.loginhelper")
    XCTAssertEqual(login.developerName, "Example Corp")
  }

  // MARK: - End-to-End: itemsFromOutput

  func testItemsFromOutputReturnsOnlyRelevantTypes() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)

    // Should include: 3 apps + 2 login items + 1 agent + 1 bg refresh = 7
    // Should exclude: 3 developers + 2 legacy agents + 1 legacy daemon
    //                 + 1 spotlight + 1 quicklook = 8
    XCTAssertEqual(items.count, 7)

    // All should have source == .backgroundTask
    for item in items {
      XCTAssertEqual(item.source, .backgroundTask)
    }
  }

  func testItemsFromOutputDeduplicates() {
    // The legacy agent "8.com.example.agent" appears in both UID -2 and
    // UID 501 but is filtered as non-relevant.  There are no duplicate
    // relevant records in our sample, so count should match unique relevant.
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)

    let labels = items.map(\.label)
    let uniqueLabels = Set(labels)
    XCTAssertEqual(labels.count, uniqueLabels.count, "All items should be unique")
  }

  func testEnabledAppHasEnabledStatus() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard let app = items.first(where: { $0.label == "com.example.sampleapp" }) else {
      XCTFail("SampleApp not found")
      return
    }
    XCTAssertEqual(app.status, .enabled)
  }

  func testDisabledAppHasDisabledStatus() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard let app = items.first(where: { $0.label == "com.example.inactiveapp" }) else {
      XCTFail("InactiveApp not found")
      return
    }
    XCTAssertEqual(app.status, .disabled)
  }

  func testDisallowedAgentHasDisabledStatus() {
    // Agent has [enabled, disallowed, notified] — user blocked it.
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard
      let agent = items.first(where: {
        $0.additionalInfo["BTM Identifier"] == "8.com.example.sampleapp.xpc"
      })
    else {
      XCTFail("SampleXPCService not found")
      return
    }
    XCTAssertEqual(agent.status, .disabled)
    XCTAssertEqual(agent.additionalInfo["Disallowed"], "Blocked by user in System Settings")
  }

  func testEnabledLoginItemHasEnabledStatus() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard
      let login = items.first(where: {
        $0.label == "com.example.sampleapp.loginhelper"
      })
    else {
      XCTFail("SampleLoginHelper not found")
      return
    }
    XCTAssertEqual(login.status, .enabled)
    XCTAssertEqual(login.additionalInfo["BTM Type"], "Login Item")
    XCTAssertEqual(login.additionalInfo["Developer"], "Example Corp")
  }

  func testDisabledLoginItemHasDisabledStatus() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard
      let login = items.first(where: {
        $0.label == "com.example.disabledhelper"
      })
    else {
      XCTFail("DisabledLoginHelper not found")
      return
    }
    XCTAssertEqual(login.status, .disabled)
  }

  func testBackgroundRefreshItem() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard
      let refresh = items.first(where: {
        $0.additionalInfo["BTM Type"] == "Background Refresh"
      })
    else {
      XCTFail("Background refresh item not found")
      return
    }
    XCTAssertEqual(refresh.label, "com.example.sampleapp")
    XCTAssertEqual(refresh.status, .disabled)  // enabled but disallowed
  }

  func testContainerAppHasEmbeddedInfo() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    guard
      let container = items.first(where: {
        $0.label == "com.example.containerapp"
      })
    else {
      XCTFail("ContainerApp not found")
      return
    }
    XCTAssertEqual(container.status, .disabled)
    XCTAssertEqual(container.additionalInfo["Bundle ID"], "com.example.containerapp")
  }

  func testItemsHaveReadOnlyReason() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    for item in items {
      XCTAssertNotNil(item.readOnlyReason, "All BTM items should have a readOnlyReason")
    }
  }

  func testItemsAreNotEditableByDefault() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    for item in items {
      XCTAssertFalse(item.isEditable, "\(item.label) should not be editable in safe mode")
    }
  }

  func testItemsBecomeEditableWithForceEditable() {
    let scanner = BTMScanner()
    let items = scanner.itemsFromOutput(sampleDumpOutput)
    for item in items {
      let forced = item.withForceEditable(true)
      XCTAssertTrue(forced.isEditable, "\(item.label) should be editable in power mode")
    }
  }

  // MARK: - Helper Tests

  func testStripNumericPrefix() {
    XCTAssertEqual(BTMScanner.stripNumericPrefix("2.com.example.app"), "com.example.app")
    XCTAssertEqual(BTMScanner.stripNumericPrefix("16.com.example.helper"), "com.example.helper")
    XCTAssertEqual(BTMScanner.stripNumericPrefix("4096.com.example.app"), "com.example.app")
    XCTAssertEqual(BTMScanner.stripNumericPrefix("Unknown Developer"), "Unknown Developer")
    XCTAssertEqual(BTMScanner.stripNumericPrefix("com.example.app"), "com.example.app")
  }

  func testPathFromFileURL() {
    XCTAssertEqual(
      BTMScanner.pathFromFileURL("file:///Applications/Foo.app/"),
      "/Applications/Foo.app"
    )
    XCTAssertEqual(
      BTMScanner.pathFromFileURL("file:///Applications/My%20App.app/"),
      "/Applications/My App.app"
    )
    XCTAssertNil(BTMScanner.pathFromFileURL("Contents/Library/LoginItems/Helper.app"))
  }

  func testBTMItemTypeFromRawField() {
    XCTAssertEqual(BTMItemType(rawField: "developer (0x20)"), .developer)
    XCTAssertEqual(BTMItemType(rawField: "app (0x2)"), .app)
    XCTAssertEqual(BTMItemType(rawField: "login item (0x4)"), .loginItem)
    XCTAssertEqual(BTMItemType(rawField: "agent (0x8)"), .agent)
    XCTAssertEqual(BTMItemType(rawField: "legacy agent (0x10008)"), .legacyAgent)
    XCTAssertEqual(BTMItemType(rawField: "legacy daemon (0x10010)"), .legacyDaemon)
    XCTAssertEqual(BTMItemType(rawField: "background app refresh (0x1000)"), .backgroundRefresh)
    XCTAssertEqual(BTMItemType(rawField: "spotlight (0x40)"), .spotlight)
    XCTAssertEqual(BTMItemType(rawField: "quicklook (0x800)"), .quicklook)
  }

  // MARK: - Edge Cases

  func testEmptyOutputReturnsNoRecords() {
    let records = BTMScanner.parseRecords(from: "")
    XCTAssertTrue(records.isEmpty)
  }

  func testOutputWithOnlyHeadersReturnsNoRecords() {
    let output = """
      ========================
       Records for UID 501 : 12345678-ABCD-EF01-2345-67890ABCDEF0
      ========================

       ServiceManagement migrated: true
       LaunchServices registered: true

       Items:

      """
    let records = BTMScanner.parseRecords(from: output)
    XCTAssertTrue(records.isEmpty)
  }

  func testMalformedRecordWithNoIdentifierIsSkipped() {
    let output = """
      ========================
       Records for UID 501 : 12345678-ABCD-EF01-2345-67890ABCDEF0
      ========================

       Items:

       #1:
                   UUID: AAAA-BBBB
                   Name: Bad Record
                   Type: app (0x2)

      """
    let records = BTMScanner.parseRecords(from: output)
    XCTAssertTrue(records.isEmpty, "Records without Identifier should be skipped")
  }
}
