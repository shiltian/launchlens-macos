import AppKit
import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum ItemFilter: String, CaseIterable, Identifiable {
  case all
  case userLaunchAgents
  case localLaunchAgents
  case localLaunchDaemons
  case backgroundItems

  var id: String { rawValue }

  var title: String {
    switch self {
    case .all:
      return "All Items"
    case .userLaunchAgents:
      return "User LaunchAgents"
    case .localLaunchAgents:
      return "Local LaunchAgents"
    case .localLaunchDaemons:
      return "Local LaunchDaemons"
    case .backgroundItems:
      return "Background Items"
    }
  }

  func matches(_ item: StartupItem) -> Bool {
    switch self {
    case .all:
      return true
    case .userLaunchAgents:
      return item.source == .userLaunchAgent
    case .localLaunchAgents:
      return item.source == .localLaunchAgent
    case .localLaunchDaemons:
      return item.source == .localLaunchDaemon
    case .backgroundItems:
      return item.source == .backgroundTask
    }
  }
}

@MainActor
final class ItemsViewModel: ObservableObject {
  @Published private(set) var items: [StartupItem] = []
  @Published private(set) var isLoading: Bool = false
  @Published private(set) var isAuthorized: Bool = false
  @Published private(set) var errorMessage: String?
  @Published private(set) var infoMessage: String?
  @Published private(set) var showOpenLoginItems: Bool = false
  @Published private(set) var logEntries: [OperationLogEntry] = []
  @Published var backupBeforeRemove: Bool = true
  @AppStorage("powerMode") var powerMode: Bool = false

  private let logStore: OperationLogStore
  private let actionCoordinator: ActionCoordinator
  private let authSession: AuthorizationSession
  private var logCancellable: AnyCancellable?

  init() {
    // Single shared AuthorizationSession — used by both the action layer
    // (toggle / remove) and the scanner (reading system-domain state).
    let authSession = AuthorizationSession()
    let helperClient = PrivilegedHelperClient(authSession: authSession)
    let logStore = OperationLogStore()
    let actionCoordinator = ActionCoordinator(helperClient: helperClient, logStore: logStore)

    self.authSession = authSession
    self.logStore = logStore
    self.actionCoordinator = actionCoordinator

    logCancellable = logStore.$entries
      .receive(on: DispatchQueue.main)
      .sink { [weak self] entries in
        self?.logEntries = entries
      }
  }

  /// Build a repository whose scanners use the privileged runner when authorized.
  private func makeRepository() -> StartupItemRepository {
    let privilegedRunner: CommandRunning? =
      authSession.isAuthorized ? PrivilegedCommandRunner(authSession: authSession) : nil
    let scanner = LaunchdScanner(privilegedRunner: privilegedRunner)
    return StartupItemRepository(launchdScanner: scanner, privilegedRunner: privilegedRunner)
  }

  /// Prompt the user for admin credentials, then re-scan so that
  /// BTM items and system-domain status become visible.
  func authorize() {
    errorMessage = nil
    infoMessage = nil

    do {
      try authSession.authorize()
      isAuthorized = authSession.isAuthorized
      refresh()
      infoMessage = "Admin access granted — \(items.count) item(s) loaded."
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func refresh() {
    isLoading = true
    isAuthorized = authSession.isAuthorized
    let repository = makeRepository()
    var fetched = repository.fetchItems()

    let pm = UserDefaults.standard.bool(forKey: "powerMode")
    if pm {
      fetched = fetched.map { $0.withForceEditable(true) }
    }

    items = fetched
    isLoading = false
    NSLog(
      "[ViewModel] Refresh done — %d items loaded (auth=%@, powerMode=%@)",
      items.count,
      authSession.isAuthorized ? "YES" : "NO",
      pm ? "ON" : "OFF")
  }

  /// Re-apply forceEditable on existing items without re-scanning.
  /// Called when the Power Mode setting changes.
  func reapplyPowerMode() {
    let pm = UserDefaults.standard.bool(forKey: "powerMode")
    items = items.map { $0.withForceEditable(pm) }
    NSLog(
      "[ViewModel] Power mode toggled to %@ — updated %d items",
      pm ? "ON" : "OFF", items.count)
  }

  func toggleItem(_ item: StartupItem) {
    errorMessage = nil
    infoMessage = nil
    showOpenLoginItems = false

    do {
      let newStatus = try actionCoordinator.toggle(item: item)
      infoMessage = "Updated \(item.label) to \(newStatus.rawValue)."
      // In-place update AND full refresh (now that the auth session is
      // open, the scanner can read the system disabled map correctly).
      if let index = items.firstIndex(where: { $0.id == item.id }) {
        items[index] = item.withStatus(newStatus)
      }
      refresh()
    } catch let error as LaunchctlServiceError where error == .btmItemNotSupported {
      errorMessage = error.localizedDescription
      showOpenLoginItems = true
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  /// Toggle multiple items at once.  Each item is toggled individually
  /// through the persistent root shell (no extra prompts).
  func toggleItems(_ itemsToToggle: [StartupItem]) {
    errorMessage = nil
    infoMessage = nil
    showOpenLoginItems = false

    var succeeded = 0
    var failed = 0
    var lastError: String?
    var hasBTMError = false

    for item in itemsToToggle where item.isEditable {
      do {
        let newStatus = try actionCoordinator.toggle(item: item)
        if let index = items.firstIndex(where: { $0.id == item.id }) {
          items[index] = item.withStatus(newStatus)
        }
        succeeded += 1
      } catch let error as LaunchctlServiceError where error == .btmItemNotSupported {
        failed += 1
        lastError = error.localizedDescription
        hasBTMError = true
      } catch {
        failed += 1
        lastError = error.localizedDescription
      }
    }

    if failed > 0 {
      errorMessage = "Toggled \(succeeded), failed \(failed). Last error: \(lastError ?? "unknown")"
      showOpenLoginItems = hasBTMError
    } else {
      infoMessage = "Toggled \(succeeded) item(s)."
    }
    refresh()
  }

  func removeItem(_ item: StartupItem) {
    errorMessage = nil
    infoMessage = nil
    showOpenLoginItems = false

    do {
      try actionCoordinator.remove(item: item, backupBeforeRemove: backupBeforeRemove)
      infoMessage = "Removed \(item.label)."
      refresh()
    } catch let error as LaunchctlServiceError where error == .btmItemNotSupported {
      errorMessage = error.localizedDescription
      showOpenLoginItems = true
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  /// Remove multiple items at once.
  func removeItems(_ itemsToRemove: [StartupItem]) {
    errorMessage = nil
    infoMessage = nil
    showOpenLoginItems = false

    var succeeded = 0
    var failed = 0
    var lastError: String?
    var hasBTMError = false

    for item in itemsToRemove where item.isEditable {
      do {
        try actionCoordinator.remove(item: item, backupBeforeRemove: backupBeforeRemove)
        succeeded += 1
      } catch let error as LaunchctlServiceError where error == .btmItemNotSupported {
        failed += 1
        lastError = error.localizedDescription
        hasBTMError = true
      } catch {
        failed += 1
        lastError = error.localizedDescription
      }
    }

    if failed > 0 {
      errorMessage = "Removed \(succeeded), failed \(failed). Last error: \(lastError ?? "unknown")"
      showOpenLoginItems = hasBTMError
    } else {
      infoMessage = "Removed \(succeeded) item(s)."
    }
    refresh()
  }

  func exportBackups() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "startup-manager-backups.json"
    panel.allowedContentTypes = [UTType.json]
    panel.canCreateDirectories = true

    guard panel.runModal() == .OK, let targetURL = panel.url else {
      return
    }

    do {
      try actionCoordinator.exportBackups(to: targetURL)
      infoMessage = "Exported backups to \(targetURL.path)."
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func importBackups() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [UTType.json]
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK, let sourceURL = panel.url else {
      return
    }

    do {
      let imported = try actionCoordinator.importBackups(from: sourceURL)
      infoMessage = "Imported \(imported) backup record(s)."
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  func clearMessages() {
    errorMessage = nil
    infoMessage = nil
  }

  func clearLog() {
    logStore.clear()
  }
}
