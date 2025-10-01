# Given Task: Migration to SQLite

## Who you are

You are a senior macOS development specialist with expertise in:

- Swift programming language and iOS/macOS development frameworks
- SQLite database design and optimization for desktop applications
- Apple's Human Interface Guidelines and App Store requirements
- Security best practices including data encryption and keychain integration
- Performance optimization for database-intensive applications
- Comprehensive testing strategies including unit, integration, and UI testing
- Memory management and thread safety in multi-threaded environments
- Code documentation and maintainable architecture design

## Description:

Currently, the application holds the entitlement "com.apple.security.files.user-selected.read-write" which is just disabled. The reason is that I want you to migrate from file-based storage to SQLite database for improved performance, reliability, and maintainability.

## Technical Requirements:

- Create a `DatabaseService` composable that manages SQLite3 database lifecycle, schema creation, and CRUD operations for settings and profiles with proper schema design
- Database must be created on app launch if it doesn't exist in the app's sandboxed Documents directory
- Create these tables: "settings", "profiles", "monitors", "tiles", "debug_messages"
- **Settings table** holds: accentColorPreference, debounceDelay, isAdvancedDebugEnabled, isBasicDebugEnabled, displayLanguage (renamed from language), overlayOpacity,
  profileManagerShortcut: {
  "character" : "D",
  "keyCode" : 2,
  "modifiersRaw" : 393216
  },
  tileOverlayOpacity, utilityKey
- **Profiles table** holds: id, isActive, monitors (one-to-one reference to: "monitors-table id")
- **Monitors table** holds: id, device, frameX, frameY, isConnected, tiles (one-to-many reference to: "tiles-table id")
- **Tiles table** holds: id, endX, endY, size, startX, startY, zIndex (many-to-one reference with: "monitors-table id")
- **Debug messages table** holds all debug message data: message, group, session, date, id
- Each table contains individual data entries, except for profileManagerShortcut which is stored as JSON
- Implement professional database structure with proper normalization and clear table relationships
- **Volatile data** like: currentMonitorName, currentActiveProfile, activeWindowPid, activeWindowTitle, isMouseDown, isDragging, isUtilityKeyPressed, hasAccessibilityPerm - are saved in Memory for high frequent access
- Implement continuous monitoring of accessibility permissions with dynamic UI updates to change trayMenu and enable/disable functionality
- All touched code must be properly refactored to use the new Database solution with no dead code
- Handle all possible errors and edge-cases with clean, maintainable code
- Live Reader for debug view should only run when advanced debugging is active and the debug view is visible
- Debug log should only write new lines when database has actions (saving new values)
- Optimize database operations for performance and minimize unnecessary writes
- Prevent error: "Extra argument 'notNull' in call"
- Add data validation and sanitization
- Implement secure file deletion when removing the database

## Success Criteria:

- All technical requirements are met
- Fully obey Apple's guidelines and be 100% compliant for App Store publishing
- Application functions like before but faster and more reliable with professional database
- Global "settings" are saved in the Database table and valid for every selected Profile
- Each Profile holds its own Tiles with proper relationships
- All old file-based logic handling Profile-Data or Global Settings is refactored to use Database-Composable
- Reset Settings button in "SettingsView" resets the Database Global "settings" object to defaults
- "Wipe profiles data" button in "SettingsView" renamed to "Reset profiles data" and deletes all Profiles and related Tiles from the Database
- New button "Wipe database" that fully deletes the database and re-creates it based on defaults
- JSON Viewer in "BackupView" shows live data from Database as per example JSON format
- When saving Backup file remains JSON and looks like example JSON
- When importing Backup-File, current Database-Data gets replaced with imported Data
- DebugView shows new debugGridCell with current Database-Path that can be copied to clipboard
- DebugLog shows all operations done on the Database with clear messages like:
  "Created Database at Path: ...", "Inserted new Profile with id: ...", "Updated Settings", "Deleted Profile with id: ...", "Wiped all Profiles", "Reset Settings to Defaults"

## Information:

I've already added SQLite package. You can use it with this: "import SQLite"

## Apple Compliance & Security Requirements:

- Store database in app's sandboxed Documents directory
- Implement proper file permissions and access controls (read-only for backup files, read-write for database)
- Handle database corruption gracefully without crashing
- Follow App Store Review Guidelines for data storage
- Ensure all user data is properly protected with appropriate encryption where needed
- Implement proper error handling for database access failures
- Add appropriate entitlements if required (revisit "com.apple.security.files.user-selected.read-write")
- Handle concurrent database access properly with proper locking mechanisms

## Performance & Reliability Requirements:

- Implement database connection management with proper lifecycle handling
- Add database migration support for future schema changes
- Include database backup/restore functionality
- Implement transactional operations for data consistency
- Handle large datasets efficiently with proper memory management
- Add database health checks and recovery mechanisms

General Performance

- Implement database indexing strategy for frequently queried fields
- Add connection pooling with proper timeout handling
- Implement query optimization techniques (prepared statements)
- Include memory profiling and leak detection
- Implement lazy loading for large datasets
- Add database connection pooling

General Error Handling & Recovery

- Add comprehensive error logging with user-friendly messages
- Implement graceful degradation when database is unavailable
- Add automatic recovery from common corruption scenarios
- Include retry mechanisms for transient failures
- Implement proper stack unwinding and crash reporting
- General Quality Standards
- Follow Apple's Human Interface Guidelines
- Implement proper memory management
- Add comprehensive logging and debugging support
- Ensure thread safety for database operations
- Include proper resource cleanup and disposal

## Example JSON (current data format):

{
"createdAt" : 780904452.201544,
"profiles" : [
{
"id" : "67C344D7-23FD-48A8-8F57-39AE3FBBF7EE",
"isActive" : true,
"monitors" : [
{
"device" : "Built-in Retina Display",
"frameX" : 0,
"frameY" : 0,
"isConnected" : true,
"tiles" : [
{
"endX" : 491.4609375,
"endY" : 913.87109375,
"id" : "FEB41C29-9745-4465-9D8A-612B02E33FDE",
"size" : "491×802",
"startX" : 0,
"startY" : 111.53515625,
"zIndex" : 1
},
{
"endX" : 1345.35546875,
"endY" : 466.921875,
"id" : "97207CED-142F-4087-90F3-7EEA714B7644",
"size" : "737×351",
"startX" : 607.6875,
"startY" : 115.671875,
"zIndex" : 1
},
{
"endX" : 1345.35546875,
"endY" : 913.87109375,
"id" : "5B86118A-5B78-4AE7-9BE1-DB5B230DC901",
"size" : "736×348",
"startX" : 608.390625,
"startY" : 565.76171875,
"zIndex" : 2
}
],
"totalHeight" : 982,
"totalWidth" : 1512
},
{
"device" : "38GL950G",
"frameX" : 1512,
"frameY" : -618,
"isConnected" : true,
"tiles" : [
{
"endX" : 5351.984375,
"endY" : 1192.46875,
"id" : "48B6C6B5-8A3D-4ADB-9A83-7EC4F3D8766D",
"size" : "1920×1167",
"startX" : 3431.08984375,
"startY" : 25,
"zIndex" : 0
},
{
"endX" : 3431.08984375,
"endY" : 1451.93359375,
"id" : "B8030D06-81D6-412D-B8E7-6D628BB2DC50",
"size" : "1919×1426",
"startX" : 1512,
"startY" : 25,
"zIndex" : 1
},
{
"endX" : 2435.80859375,
"endY" : 1600,
"id" : "1574C140-4174-4374-A488-BF9B3FCE9196",
"size" : "923×743",
"startX" : 1512,
"startY" : 856.19921875,
"zIndex" : 2
},
{
"endX" : 3431.08984375,
"endY" : 1600,
"id" : "29A1D050-C058-4773-B55D-A31322121F4E",
"size" : "995×743",
"startX" : 2435.80859375,
"startY" : 856.19921875,
"zIndex" : 3
},
{
"endX" : 5351.984375,
"endY" : 1600,
"id" : "DB069961-D7F9-4453-B1D0-3EC8200505AA",
"size" : "1341×1017",
"startX" : 4010.94921875,
"startY" : 582.4609375,
"zIndex" : 4
},
{
"endX" : 5351.984375,
"endY" : 1600,
"id" : "21E30C39-2302-4B16-A5D9-ED39DA0F77D3",
"size" : "1920×407",
"startX" : 3431.08984375,
"startY" : 1192.46875,
"zIndex" : 5
}
],
"totalHeight" : 1600,
"totalWidth" : 3840
}
],
"name" : "Homeoffice",
"order" : 0
}
],
"settings" : {
"accentColorPreference" : "purple",
"debounceDelay" : 0.5,
"isAdvancedDebugEnabled" : false,
"isBasicDebugEnabled" : true,
"language" : "en",
"overlayOpacity" : 0.33,
"profileManagerShortcut" : {
"character" : "D",
"keyCode" : 2,
"modifiersRaw" : 393216
},
"tileOverlayOpacity" : 0.15,
"utilityKey" : "Right Mouse Button"
},
"version" : 1
}
