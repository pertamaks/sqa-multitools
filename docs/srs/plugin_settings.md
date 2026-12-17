# SRS: Settings Dashboard (plugin_settings)

## 1. Introduction
### Purpose
Describe the functional and non-functional requirements for the central configuration hub of SQA-Multitools.

### Scope
The tool is called **Settings Dashboard**. It manages app-wide preferences, plugin activation, and tiered support rewards. It will **not** manage external system settings.

### Definitions & Abbreviations
- **Supporter Tier:** A classification of user contribution levels (1-3).
- **Redemption Code:** A unique string used to unlock tiers.

### References
- [Core Architecture SRS](00_core.md)

## 2. Overall Description
### Product Perspective
This is a core standalone plugin for SQA-Multitools, utilizing the standard `SqaPlugin` interface.

### Product Functions
- **Theme Selection:** User switches between Light/Dark/System.
- **Accent Customization:** Standardized Material 3 seed colors.
- **Plugin Management:** Toggling individual plugin visibility.
- **General Menu**: Use `SqaPluginScrollableContent` to center the primary settings cards (Appearance, Locale, System Information).
- **Plugins List**: Uses `ListView` for efficient scrolling and top-alignment of the toggle list.
- **Coffee Shop**: Use `SqaPluginScrollableContent` to center the donation and meta-game stats.
- **Standard User:** QA Engineers and Developers using the tool.

### Operating Environment
- **Platform:** Windows Desktop.

### Design & Implementation Constraints
- **Framework:** Flutter.
- **Icon:** `Symbols.settings`.

## 3. System Features (Functional Requirements)
### Theme Configuration
- **Description:** Allow user to change the visual app experience.
- **Inputs:** User clicks Theme/Accent menu options.
- **Processing:** Updates the `themeSettingsProvider`, which triggers a global repaint.
- **Outputs:** Updated UI colors and modes.

### Window Behavior & Startup
- **Description:** Manage how the application interacts with the host OS environment.
- **Features:**
    - **Always on Top:** Toggle to force the toolbar to float above all other windows (disabled/ignored on Wayland).
    - **Auto Run on Startup:** Register the app to start automatically on OS login. For Microsoft Store (MSIX) builds, uses the native Windows `StartupTask` API (`sqa_multitools_startup`) and cleans up any legacy `HKCU\...\Run` entries so Store updates always launch the latest version. For portable/unpacked builds, uses intent-based persistence to self-heal and update registry/autostart paths when moved.
    - **Show App in Taskbar / Dock:** Toggles whether the application acts as a background daemon (system tray only) or a standard desktop window.
    - **Integrate with Linux System:** (Linux only) Automatically registers the portable `.desktop` file and system icon in `~/.local/share/applications/` and provides self-healing paths if the binary is moved.
- **Processing:** Updates `themeSettingsProvider` (for Always on Top) and `autoStartProvider` (using `WindowsStartupService` for MSIX `StartupTask` or `launch_at_startup` for portable builds).

### Plugin Management
- **Description:** Enable/Disable plugins at runtime.
- **Inputs:** Toggle switch state.
- **Processing:** Updates `enabledPluginsProvider` and persists state.
- **Outputs:** Main toolbar icons update dynamically.

### Lab Features & Personalization
- **Description:** Allow supporters to toggle specific Easter eggs and lab features like "Bug Squash".
- **Inputs:** User toggles the Bug Squash switch in the Coffee Shop tab.
- **Processing:** Updates `bugSquashEnabledProvider` and persists setting.
- **Outputs:** Easter egg animation is enabled/disabled immediately.

### System & About Information
- **Description:** Provide app metadata and update management.
- **Features:** 
    - Display current app version.
    - Manual "Check for Updates" trigger.
    - Direct link to the official landing page (Cloudflare Pages).
- **Processing:** Orchestrates with `VersionProvider` and `UpdateService`.

## 4. External Interface Requirements
### User Interface (UI)
- **Style:** Standard SQA Unified Design System.
- **Layout:** Vertical column of `SqaCard` components.
- **Components:** 
  - `SqaTabBar` for General/Plugins/Coffee sections.
  - `SqaSettingsTile` for all functional rows.
  - `SqaSwitch` for standardized 0.6 scaled toggles.
  - `SqaSegmentedButton` for selection modes (Theme).
  - `SqaInfoBanner` for headers and notes.
- **Colors:** Seed based.
- **External:** `url_launcher` for donation links (HTTPS).

## 5. Non-Functional Requirements (Quality Attributes)
### Performance
- Setting application speed: <50ms.

### Safety & Security
- Receipt validation: SHA-256 local checksum.

### Reliability
- Preference persistence: 100% data recovery on startup.

### Maintainability
- Isolated plugin structure.
