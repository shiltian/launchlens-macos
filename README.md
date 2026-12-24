# LaunchLens

A native macOS utility for inspecting and managing startup items — launch agents, launch daemons, login items, and Background Task Management entries.

## What It Does

LaunchLens scans multiple sources to give you a unified view of everything that runs at startup or in the background on your Mac:

- **User LaunchAgents** — `~/Library/LaunchAgents`
- **Local LaunchAgents** — `/Library/LaunchAgents`
- **Local LaunchDaemons** — `/Library/LaunchDaemons`
- **Background Task Management** — login items, apps, agents, and background refresh tasks registered through macOS BTM (via `sfltool dumpbtm`)

You can filter, search, sort, inspect details, and (for launchd-based items) toggle or remove entries — all from a single window.

## Features

- **Unified table view** with sortable columns (Label, Source, Status, Program) and full-text search
- **Sidebar filtering** by source category
- **Detail pane** showing plist fields, additional metadata, and raw XML
- **Enable / Disable** launchd services via `launchctl enable`/`disable`
- **Remove** services with optional backup (bootout + disable + delete in one privileged script)
- **Backup system** — automatic pre-removal backups stored as JSON; export and import supported
- **Operation log** — collapsible panel showing all actions with status, timestamp, and command output
- **Admin authentication** — single password prompt opens a persistent privileged shell; no repeated prompts
- **Power Mode** — opt-in setting that unlocks editing of BTM-managed items (with appropriate warnings)
- **System Settings integration** — direct link to Login Items & Extensions when BTM items can't be modified via CLI

## Requirements

- macOS 13.0 (Ventura) or later
- Swift 5.10+
- Xcode 16+

## Building

Open `LaunchLens.xcodeproj` in Xcode and build the **LaunchLens** scheme (Cmd+B). Run with Cmd+R.

Alternatively, using Swift Package Manager:

```bash
swift build
```

## Usage

1. Launch the app. Unprivileged items (user launch agents) appear immediately.
2. Click the **lock icon** in the toolbar to authenticate. This enables scanning of system-domain items and BTM entries.
3. Use the sidebar to filter by category, or search by label/program/source.
4. Select items to inspect details, toggle enable/disable, or remove.
5. The **Operation Log** at the bottom tracks all actions performed.

For BTM items (login items, background tasks), these are managed by macOS and cannot be toggled via `launchctl`. The app will direct you to **System Settings → Login Items & Extensions** when needed. Enable **Power Mode** in Settings (Cmd+,) to see BTM items as editable, with the understanding that CLI-based actions may not apply to them.

## Tests

The test suite covers plist parsing, launchctl command generation, scanner path classification, and BTM output parsing with sanitized sample data.

Run tests in Xcode with Cmd+U, or:

```bash
swift test
```

## License

See [LICENSE](LICENSE) for details.
