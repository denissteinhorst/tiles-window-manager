# Given Task: Implementation of an "per Monitor"-Coordinate System

Find a reliable way for TilesWM to handle coordinates on an "per monitor"-Coordinate System so that the orientation and alignment of the monitors doesn't matter.

## Who you are

You are a senior macOS development specialist with expertise in:

- Swift programming language and iOS/macOS development frameworks
- Swift 5.9+, AppKit / SwiftUI, Accessibility API.
- Comfortable with low‑level geometry (CGRect, NSScreen, CGDisplay), coordinate‑space conversions and multi‑display handling.
- Experienced in clean architecture, error handling and App Store compliance.
- Apple's Human Interface Guidelines and App Store requirements
- Comprehensive testing strategies including unit, integration, and UI testing
- Memory management and thread safety in multi-threaded environments
- Code documentation and maintainable architecture design

## Description:

The code currently assumes that the global coordinate space always starts at the top‑left of the most left Monitor (0 × 0). That works while all displays are “inline” (their tops line up), but it breaks as soon as any monitor is offset vertically (or horizontally).

## Technical Requirements:

- All touched code must be properly refactored, no dead code!
- Handle all possible errors and edge-cases with clean, maintainable code
- instead of blowing up files in size, refactor helper functions in the /utils folder under a name that makes sense

## 🛠️ Technical Details & Constraints

1. **Use Apple‑provided geometry** – never roll your own pixel‑to‑point conversion.

   - `NSScreen.backingScaleFactor` gives you the device‑pixel → point ratio for each display.
   - For rotated displays (`kCGDisplayRotation`) use `CGDisplayBounds` (which already returns a rect in **global** points, correctly rotated).

2. **Global vs. Local** – macOS treats the _global_ space as a single Cartesian plane where origins can be negative. Your `Monitor.boundsInLocal` must always start at `(0, 0)` and have width/height equal to the display’s logical resolution (`pixelWidth / scaleFactor`).

3. **Edge‑cases**

   - A monitor may be completely above or left of the primary screen → its global origin will be negative.
   - Two monitors can overlap (rare but possible) – in that case `globalPointToLocal` should return the _frontmost_ monitor (use `CGWindowListCopyWindowInfo` order or simply the first match from `NSScreen.screens`).
   - Displays can be added/removed while the app is running – listen to `NSApplication.didChangeScreenParametersNotification` and rebuild the `MonitorManager` cache.

4. **Performance** – coordinate conversion is O(1). The only “heavy” work is enumerating screens when the system notifies a change; this is negligible compared to window‑placement operations.

5. **No backward compatibility** – because tile data will now be stored in _local_ coordinates, old profile files (which contain global values) must be considered invalid and ignored. You can simply delete them on first launch after the update or show an alert that “profiles need to be recreated”.

## Deliverables

| 1️⃣ | **`MonitorCoordinateSystem` module** | A small, well‑documented Swift package (or folder inside the app) that: <br>• Detects every active display (`NSScreen`, `CGDirectDisplayID`).<br>• Exposes a struct `Monitor` with:<br> - `id : CGDirectDisplayID` <br> - `frameInGlobal : CGRect` (origin in the _global_ coordinate space)<br> - `boundsInLocal : CGRect` (0‑based origin, size = physical resolution in points, taking the display’s backing‑scale factor into account).<br> - Helper methods `globalToLocal(_:)`, `localToGlobal(_:)`.<br>• Provides a singleton/registry `MonitorManager.shared.monitors` sorted by ID or primary flag. |
| 2️⃣ | **Coordinate‑conversion helpers** (public API) | `swift\n/// Convert a point that is expressed in the *global* macOS coordinate space to the local space of the monitor that contains it.\nfunc globalPointToLocal(_ p: CGPoint) -> (monitor: Monitor, local: CGPoint)?\n\n/// Convert a rectangle that is expressed **relative to a specific monitor** into global coordinates.\nfunc rectInMonitor(_ r: CGRect, on monitorID: CGDirectDisplayID) -> CGRect?\n` |
| 3️⃣ | **Refactored window‑placement code** | All existing calls that set `kAXPositionAttribute` / `kAXSizeAttribute` must now use the new helpers. The workflow becomes:<br>1. Determine _target monitor_ (e.g., the monitor where the cursor currently lives or the monitor selected by the user).<br>2. Compute a **local** tile rectangle (`CGRect(x:0…width, y:0…height)`).<br>3. Convert to global with `monitor.localToGlobal(rect)`.<br>4. Send the global rect to AX. |
| 4️⃣ | **Tile‑drawing / preview UI** | The mini‑preview that shows a profile must be built from each monitor’s _local_ bounds, not from a single global canvas. Each monitor gets its own sub‑view whose origin is (0, 0) for that screen. The preview therefore reflects the real physical arrangement automatically. |
| 5️⃣ | **Tests** | • Unit tests for every conversion routine (including rotated displays and negative origins).<br>• Integration test that creates a profile, draws tiles, saves it, reloads it and asserts that the saved `CGRect`s are identical to the _local_ rectangles used during drawing.<br>• UI‑test that moves a window into a tile on a secondary monitor and verifies (via AX) that the final global position matches the expected tile. |
| 6️⃣ | **Documentation** | • Inline SwiftDoc for all public types/functions.<br>• A short “Architecture Overview” markdown file describing how the per‑monitor system works and how to add new monitors at runtime. |
| 7️⃣ | **App‑Store compliance checklist** | • No private APIs.<br>• All accessibility calls guarded by `AXIsProcessTrustedWithOptions` and a graceful fallback UI if permission is missing.<br>• No hard‑coded screen coordinates in strings, nibs or assets. |

## Success Criteria:

- All technical requirements are met
- When creating a new Profile, i can immediately see the current orientation of the screens in the miniPreview
- Each Monitor holds uses its own Coordinate System
- The cursor position is not dependent on the global-coordinates, but on each monitors resolution itself
- old profile backups should not work anymore due to the changed coordinate system, no backwards compatibility
- the drawing "and saving" of tiles uses the new coordinate system,
- the highlighting uses the new coordinate system
- the window resizing works with the new coordinate system
- windows get positioned/resized exactly in the tiles that are shown, not below not above
- Fully obey Apple's guidelines and be 100% compliant for App Store publishing
- Application functions like before but faster and more reliable on a per monitor basis
- **Per‑monitor system works** – moving/resizing a window to any tile lands exactly inside that tile, regardless of monitor offsets or rotations.
- **Mini‑preview reflects true monitor layout** immediately after creating a profile.
- All existing UI (tile drawing, highlighting, cursor snapping) uses the new local coordinates; no visual drift remains.
- Old profiles are rejected (or automatically migrated with a clear warning).
- The codebase compiles cleanly, passes all unit/integration tests and meets Apple’s App‑Store guidelines (no private APIs, proper accessibility handling, sandbox entitlements if needed).
- Performance impact is neutral or better (no noticeable lag when creating/resizing tiles).

## General Performance

- Add connection pooling with proper timeout handling
- Implement query optimization techniques (prepared statements)
- Include memory profiling and leak detection

## General Error Handling & Recovery

- Add automatic recovery from common corruption scenarios
- Include retry mechanisms for transient failures
- Implement proper stack unwinding and crash reporting
- General Quality Standards
- Implement proper memory management
- Include proper resource cleanup and disposal
