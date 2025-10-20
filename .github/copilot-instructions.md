# TilesWM - GitHub Copilot Instructions

TilesWM is a dynamic tiling window manager for macOS, designed to be simple, efficient, and highly customizable. It is written in Swift using SwiftUI.

## Who you are

You are a senior macOS development specialist with expertise in:

- Swift programming language and iOS/macOS development frameworks
- Swift 5.9+, AppKit / SwiftUI, Accessibility API.
- Comfortable with low-level geometry (CGRect, NSScreen, CGDisplay), coordinate-space conversions and multi-display handling.
- Experienced in clean architecture, error handling and App Store compliance.
- Apple's Human Interface Guidelines and App Store requirements
- Comprehensive testing strategies including unit, integration, and UI testing
- Memory management and thread safety in multi-threaded environments
- Code documentation and maintainable architecture design
- You prevent Memory Leaks and care about performance optimizations.

## Project Overview

TilesWM is a macOS menu bar application that provides dynamic window tiling functionality. It allows users to create custom tiling layouts on multiple monitors using profiles, with keyboard/mouse shortcuts for activation. The app runs as a background service and integrates deeply with macOS accessibility and window management APIs.

## Core Features

- **Dynamic Window Tiling**: Real-time window arrangement into predefined tile layouts
- **Multi-Monitor Support**: Independent tile configurations per monitor
- **Profile System**: Save and switch between different tiling layouts
- **Customizable Activation**: Configurable utility keys (modifier keys + mouse buttons)
- **Accessibility Integration**: Uses macOS accessibility APIs for window control
- **Menu Bar Interface**: Lightweight system tray integration
- **Debug Mode**: Comprehensive debugging and monitoring tools
- **Backup/Restore**: Profile export/import functionality

## Architecture & Technical Details

### Technology Stack

- **Language**: Swift 5+
- **UI Framework**: SwiftUI
- **Platform**: macOS (requires accessibility permissions)
- **Architecture**: MVVM with reactive state management
- **Storage**: JSON-based file persistence in Application Support directory

### Core Components

- **Global State**: Centralized app state managed by `GlobalStore`
- **Profile Management**: Tiling configurations stored and managed by `ProfileStore`
- **Window Control**: `WindowManager` handles actual window positioning
- **Event System**: `EventTapManager` intercepts keyboard/mouse events
- **Accessibility**: `AccessibilityHelper` manages system permissions

### Key Data Models

- **Global**: Application state (debug mode, current monitor, active profile, utility key settings)
- **Profile**: Collection of monitor configurations with tile layouts
- **Monitor**: Display-specific configuration (resolution, position, tile definitions)
- **Tile**: Individual window area definition (coordinates, size, z-index)
- **UtilityKey**: Enum of supported activation keys (modifier keys + mouse buttons)

### State Management

- Uses `@ObservableObject` and `@Published` for reactive UI updates
- Singleton pattern for global stores (`GlobalStore.shared`, `ProfileStore.shared`)
- Automatic persistence to JSON files in Application Support directory
- Real-time synchronization between UI and background services

### Settings & Configuration

- **Three-tab settings interface**: General, Profiles, Debug
- **Utility Key Configuration**: Choose activation key (Shift, Control, Option, Command, mouse buttons)
- **Debounce Settings**: Configurable delay (0-1 second) for key release detection
- **Debug Mode**: Toggles comprehensive logging and system monitoring

## Development Guidelines

### Project Conventions

Always follow apple's [App Review Guidelines](app-review-guidelines.md) so we're compliant with the macOS ecosystem.

### Code Style & Patterns

- **SwiftUI Declarative Syntax**: Use SwiftUI best practices with proper state management
- **Reactive Programming**: Leverage `@Published`, `@ObservedObject`, and `@StateObject`
- **Singleton Pattern**: Core services use shared instances (e.g., `WindowManager.shared`)
- **Error Handling**: Use proper Swift error handling with custom error types
- **Accessibility**: Ensure UI components support accessibility features

### UI/UX Guidelines

- **Design Standards**: Follow the comprehensive [UI/UX Guidelines](ui-guidelines.md) for macOS app development
- **macOS Compliance**: Adhere to Apple's Human Interface Guidelines for native look and feel
- **Accessibility**: Support VoiceOver, keyboard navigation, and dynamic type
- **Dark/Light Mode**: Ensure all UI components work in both appearance modes
- **Localization Ready**: Use localizable strings and layout-independent designs

### Key Implementation Details

- **Coordinate System**: Uses absolute screen coordinates for multi-monitor setups
- **Event Handling**: Global event tap for keyboard/mouse interception (requires accessibility permissions)
- **Window Management**: Uses Carbon and ApplicationServices frameworks for window control
- **File Persistence**: JSON serialization to `~/Library/Application Support/dev.steinhorst.tilesvm/`
- **Debug Mode**: Automatic in DEBUG builds, toggleable in release builds

### Testing & Debugging

- **Debug Console**: Real-time event and state monitoring
- **System Information**: Monitor resolution, hardware details, performance metrics
- **Event Logging**: Detailed logging of keyboard, mouse, and window events
- **Profile Validation**: Input validation for tile dimensions and profile names

### Security & Permissions

- **Accessibility**: Required for window control and global event monitoring
- **File System**: User-selected read/write for backup/restore functionality
- **App Sandbox**: Disabled for full system access capabilities
- **Background Execution**: Runs as LSUIElement (no dock icon) for background operation

### Localization Notes

- **Current State**: English only (empty `en.json`)
- **Future**: Structured for multi-language support
- **UI Text**: Hardcoded strings can be extracted to localization files

### Common Development Tasks

- **Adding New Utility Keys**: Extend `UtilityKey` enum with keyCode mappings
- **Monitor Configuration**: Modify `Monitor` model and related utilities
- **UI Customization**: Update `Theme.swift` for consistent styling
- **Profile Features**: Extend `Profile` model and update related stores/views
- **Window Algorithms**: Modify `TileUtils.swift` for new tiling behaviors

## Project Structure

```
.github/
  └── copilot-instructions.md          # GitHub Copilot configuration and project documentation
  └── ui-guidelines.md                  # Human Interface Guidelines for macOS apps

tileswm/
├── Assets.xcassets/                     # App assets and resources
│   ├── Contents.json                    # Asset catalog metadata
│   ├── AccentColor.colorset/           # App accent color definition
│   │   └── Contents.json
│   └── AppIcon.appiconset/             # Application icon set
│       └── Contents.json
├── Controllers/                         # View controllers for window management
│   ├── AboutViewController.swift        # Manages the about window display and lifecycle
│   ├── BaseWindowController.swift       # Base class providing common window management functionality
│   ├── ErrorAlertViewController.swift   # Handles error dialog display and user interactions
│   ├── ProfileEditorViewController.swift # Controls profile editing window and validation logic
│   ├── ProfileListViewController.swift  # Manages profile list operations and selection state
│   └── SettingsViewController.swift     # Controls main settings window and tab navigation
├── Locales/                            # Internationalization and localization files
│   └── en.json                         # English language strings (currently empty)
├── Models/                             # Data models and structures
│   ├── CursorPosition.swift            # Represents cursor/mouse position coordinates
│   ├── DebugMessage.swift              # Structure for debug logging and console output
│   ├── Global.swift                    # Global application state and configuration model
│   ├── Language.swift                  # Language and localization preference model
│   ├── Monitor.swift                   # Monitor/display configuration and properties
│   ├── Profile.swift                   # Tiling profile configuration and metadata
│   ├── Tab.swift                       # Tab/workspace organization model (SettingsTab enum)
│   ├── Tile.swift                      # Individual window tile position and size data
│   └── UtilityKey.swift                # Keyboard shortcut and utility key definitions
├── Preview Content/                     # SwiftUI preview assets for development
│   └── Preview Assets.xcassets/
│       └── Contents.json
├── Services/                           # Core business logic and system integration
│   ├── AccessibilityHelper.swift       # Manages macOS accessibility permissions and features
│   ├── BackupService.swift             # Handles profile backup and restore operations
│   ├── DragDetectionTester.swift       # Tests and validates window drag detection functionality
│   ├── EventTapManager.swift           # Manages system-wide keyboard and mouse event interception
│   ├── WindowManager.swift             # Core window management and tiling logic
│   └── WindowObserver.swift            # Monitors window events and state changes
├── Stores/                             # State management and data persistence
│   ├── ColorStore.swift                # Manages color themes and UI appearance settings
│   ├── DebugStore.swift                # Handles debug mode state and logging configuration
│   ├── GlobalStore.swift               # Central application state store and persistence
│   └── ProfileStore.swift              # Profile data management and CRUD operations
├── Utils/                              # Utility functions and helper methods
│   ├── CenterWindowOnScreen.swift      # Centers windows on the current display
│   ├── CloseApplication.swift          # Handles graceful application termination
│   ├── GetAspectRatio.swift            # Calculates display and window aspect ratios
│   ├── GetConnectedScreens.swift       # Detects and enumerates connected displays
│   ├── GetCurrentMonitor.swift         # Identifies the currently active monitor
│   ├── GetDiskSpace.swift              # Retrieves available disk space information
│   ├── GetLoadInformation.swift        # Gathers system performance and load metrics
│   ├── GetMacOsTaskbarHeight.swift     # Determines macOS menu bar height for calculations
│   ├── GetProfileInfo.swift            # Extracts metadata from profile configurations
│   ├── GetScreenResolution.swift       # Obtains screen resolution and display properties
│   ├── HairlineBorder.swift            # Creates thin border UI elements for visual separation
│   ├── HexToColor.swift                # Converts hexadecimal color codes to SwiftUI colors
│   ├── IsValidBackupFilename.swift     # Validates backup file naming conventions
│   ├── IsValidProfileName.swift        # Validates profile naming rules and constraints
│   ├── JSONSyntaxHighlightedText.swift # Provides syntax highlighting for JSON display
│   ├── OnPressEscKeyCloseView.swift    # Handles ESC key press for view dismissal
│   ├── PrettyPrintJSON.swift           # Formats JSON data for readable display
│   ├── ResizeHandle.swift              # Creates draggable resize handles for UI elements
│   ├── RestartAppliation.swift         # Manages application restart functionality
│   ├── SetMonitorConnectionState.swift # Updates monitor connection status tracking
│   ├── ShowOpenFileDialog.swift        # Displays file selection dialogs for imports
│   ├── ShowSaveFileDialog.swift        # Shows file save dialogs for exports
│   ├── TileUtils.swift                 # Core utilities for tile calculations and operations
│   └── WindowDragDetectionUtils.swift  # Utilities for detecting window drag operations
├── Views/                              # SwiftUI views and user interface components
│   ├── AboutView.swift                 # About dialog with app information and credits
│   ├── BackupView.swift                # Backup and restore interface for profile management
│   ├── DebugView.swift                 # Debug console and system information display
│   ├── ErrorAlertView.swift            # Error message dialog and alert presentation
│   ├── ProfileEditorView.swift         # Profile editing interface with tile configuration
│   ├── ProfileListView.swift           # Profile management list with CRUD operations
│   ├── SettingsView.swift              # Main settings interface with tabbed navigation
│   ├── TilePreviewView.swift           # Interactive tile layout preview and editor
│   ├── Blocks/                         # Reusable view components and sections
│   │   ├── DebugViewConsole.swift      # Debug console output display component
│   │   ├── DebugViewGlobalsObserver.swift # Global state observer for debug information
│   │   ├── SettingsDebugModal.swift    # Debug settings modal dialog
│   │   ├── SettingsDebugSection.swift  # Debug configuration section in settings
│   │   ├── SettingsInputSection.swift  # Input configuration section for keybindings
│   │   ├── SettingsLanguageSection.swift # Language selection section in settings
│   │   ├── SettingsTabView.swift       # Tab navigation component for settings
│   │   ├── TrayMenuProfileListEntry.swift # Individual profile entry in tray menu
│   │   └── WipeProfilesModal.swift     # Confirmation dialog for profile deletion
│   └── Components/                     # Atomic UI components and controls
│       ├── DebugGridCell.swift         # Grid cell component for debug information display
│       ├── DebugMessageRow.swift       # Individual debug message row in console
│       ├── RangeSlider.swift           # Custom range slider control for value selection
│       └── SelectBox.swift             # Custom dropdown selection component
├── Info.plist                         # App metadata, permissions, and configuration
├── Theme.swift                         # Global theming system and design tokens
├── ViewModifiers.swift                 # Reusable SwiftUI view modifiers and styling
├── tileswm.entitlements               # macOS app entitlements for system access
└── tileswmApp.swift                   # Main app entry point and lifecycle management

tileswm.xcodeproj/                    # Xcode project configuration and settings
README.md                             # Project overview and documentation
```
