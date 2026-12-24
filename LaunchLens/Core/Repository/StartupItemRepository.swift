import Foundation

struct StartupItemRepository {
  private let launchdScanner: LaunchdScanner
  private var btmScanner: BTMScanner

  init(
    launchdScanner: LaunchdScanner = LaunchdScanner(),
    btmScanner: BTMScanner = BTMScanner()
  ) {
    self.launchdScanner = launchdScanner
    self.btmScanner = btmScanner
  }

  init(
    launchdScanner: LaunchdScanner,
    privilegedRunner: CommandRunning?
  ) {
    self.launchdScanner = launchdScanner
    self.btmScanner = BTMScanner(privilegedRunner: privilegedRunner)
  }

  func fetchItems() -> [StartupItem] {
    let launchdItems = launchdScanner.scan()
    let btmItems = btmScanner.scan()

    return (launchdItems + btmItems).sorted {
      if $0.source.displayName == $1.source.displayName {
        return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
      }
      return $0.source.displayName.localizedCaseInsensitiveCompare($1.source.displayName)
        == .orderedAscending
    }
  }
}
