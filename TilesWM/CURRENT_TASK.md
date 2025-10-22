# Task: Implement Multilingual Support for TilesWM

## Objective

Replace all hardcoded user-facing strings (prefixed with 🟢) with a localization system that:

- Supports runtime language switching
- Persists language preference in database
- Falls back to English if system locale unavailable

## Current State

- All user-facing strings are prefixed with 🟢 for identification
- Language.swift enum exists with en/de/es cases
- No localization infrastructure in place
- Some 🟢 strings represent display names for internal values (e.g., utility key names, enum cases) that must maintain separation between display layer and business logic

## ⚠️ CRITICAL: Pre-Localization Refactoring Required

**See VALIDATION_REPORT.md for detailed analysis.**

Before implementing localization, the following architectural issues must be fixed to prevent breaking core functionality:

### Issue #1: Window Title String Comparisons ⛔ CRITICAL

**Files:** `tileswmApp.swift:52`, `Views/OnboardingView.swift:254`, `Views/SettingsView.swift:127,197`

**Problem:** Code uses `window.title == "🟢Settings"` to find windows, which breaks with localization.

**Required Fix:**

1. Add `identifier: NSUserInterfaceItemIdentifier` to `WindowConfig` in `Theme.swift`
2. Set `window.identifier` when creating windows in all controllers
3. Replace all `window.title ==` comparisons with `window.identifier ==`

**Example:**

```swift
// Before (BREAKS with localization):
if window.title == "🟢Settings" { ... }

// After (SAFE):
if window.identifier?.rawValue == "TilesWMSettingsWindow" { ... }
```

### Issue #2: UtilityKey rawValue Architecture ⚠️ MEDIUM PRIORITY

**File:** `Models/UtilityKey.swift`

**Problem:** `rawValue` serves dual purpose (display string + persistence key), and `id` property exposes localized string.

**Current (WRONG):**

```swift
case leftShift = "🟢Left Shift"  // rawValue used for display AND storage
var displayName: String { return self.rawValue }
var id: String { self.rawValue }  // ID = display string
```

**Required Fix:**

```swift
case leftShift = "left_shift"  // Stable identifier
var displayName: String {
    LocalizationService.shared.string("utility_key_left_shift")
}
var id: String { self.rawValue }  // Stable, not localized
```

**Migration Required:**

1. Update `legacyRawValueMap` to include all current 🟢-prefixed values
2. Test database migration with existing user data
3. Verify `fromPersistedString()` handles old values correctly

### Validation Status

- ✅ Profile selection logic (uses UUID) - SAFE
- ✅ Enum comparisons (uses cases) - SAFE
- ✅ Menu actions (uses selectors) - SAFE
- ⛔ Window finding (uses titles) - BLOCKS LOCALIZATION
- ⚠️ UtilityKey architecture - NEEDS REFACTOR

**DO NOT proceed with string replacement until Issues #1 and #2 are resolved.**

---

## Implementation Plan

### 1. Localization Architecture

Create a `LocalizationService.swift` in `/Services`:

- Singleton pattern for app-wide access
- JSON file loading from `/Locales` directory
- Caching mechanism for performance (load once, cache in memory)
- Observable to trigger UI updates on language change

### 2. JSON Structure

- File naming: `en.json`, `de.json`, `es.json` (ISO 639-1 codes)
- Organize keys hierarchically by UI context: top-level keys represent features (window, menu, profile), second-level keys represent specific strings
- Consolidate duplicate strings under common.\* namespace (e.g., buttons, actions, status messages)
- **Support string interpolation**: Use placeholders like `{0}`, `{1}` for dynamic values
  - Example: `"Resolution: {0} x {1}"` allows runtime value insertion
  - Preserve formatting patterns (dashes, dots, colons, prefixes/suffixes)
  - Example: `"• {0}"` maintains bullet point formatting
  - Example: `"{0} - {1}"` maintains dash separation between values

### 3. String Migration Steps

1. Audit all 🟢 strings and categorize by feature area
2. Identify combined/interpolated strings and extract placeholders
3. Create consolidated JSON with no duplicates
4. Replace hardcoded strings with localization calls (with placeholder replacement)
5. Remove 🟢 prefix after migration

**Critical: Separation of Display and Business Logic**

Many 🟢 strings are **display names** for internal constants, enums, or identifiers (e.g., utility key names, profile settings, menu items). The localization system must maintain strict separation:

- **Internal identifiers** (enum cases, dictionary keys, comparison values) must remain English and unchanging
- **Display strings** are the only values that should be localized
- **Menu actions, callbacks, and business logic** must reference stable identifiers, never display strings

**Example - Utility Keys:**

```swift
// ❌ WRONG: Using localized string for logic
enum UtilityKey: String {
    case shift = "Shift"  // This changes with language!
}

// ✅ CORRECT: Separate identifier from display
enum UtilityKey: String {
    case shift = "shift"  // Stable identifier

    var displayName: String {
        return LocalizationService.shared.string("utility_key_shift")  // Localized display
    }
}
```

**Example - Menu Items:**

```swift
// ❌ WRONG: Menu action depends on localized string
if menuItem.title == 🟢"Activate Profile" {
    activateProfile()
}

// ✅ CORRECT: Menu uses tag or identifier
menuItem.tag = MenuAction.activateProfile.rawValue
menuItem.title = LocalizationService.shared.string("menu_activate_profile")

// Later in action handler
if menuItem.tag == MenuAction.activateProfile.rawValue {
    activateProfile()  // Logic independent of display string
}
```

**Implementation Rules:**

1. All enums/models must have stable, English-based internal values (rawValue, keys, IDs)
2. Add computed properties (`.displayName`, `.localizedTitle`) for UI presentation
3. Never use localized strings in: comparisons, switch statements, dictionary keys, or business logic
4. Menu items, buttons, and UI elements should set both identifier (tag/id) and display text separately
5. Audit existing code for any logic that depends on display strings and refactor before localization

**Handling Combined/Interpolated Strings:**

Many strings in the codebase combine static text with dynamic values. These must be preserved using placeholder patterns:

**Examples of Combined Strings:**

1. **Simple interpolation:**

   ```swift
   // Before:
   🟢"Resolution: \(width) x \(height)"

   // JSON:
   "resolution_format": "Resolution: {0} x {1}"

   // After:
   LocalizationService.shared.string("resolution_format", width, height)
   ```

2. **Prefixed strings (bullets, dashes):**

   ```swift
   // Before:
   🟢"• \(itemName)"

   // JSON:
   "bullet_item": "• {0}"

   // After:
   LocalizationService.shared.string("bullet_item", itemName)
   ```

3. **Concatenated values:**

   ```swift
   // Before:
   🟢"\(name) - \(status)"

   // JSON:
   "name_status_format": "{0} - {1}"

   // After:
   LocalizationService.shared.string("name_status_format", name, status)
   ```

4. **Suffixed strings (units, labels):**

   ```swift
   // Before:
   🟢"\(count) items"

   // JSON:
   "item_count": "{0} items"

   // After:
   LocalizationService.shared.string("item_count", count)
   ```

**LocalizationService Implementation Requirements:**

- Must support variadic parameters: `string(_ key: String, _ args: CVarArg...) -> String`
- Use `String(format:)` internally for placeholder replacement
- Preserve order and formatting of placeholders
- Handle missing arguments gracefully (return key name as fallback)

### 4. Database Integration

Add to `AppSettings.swift` or relevant model:

```swift
var selectedLanguage: String = Language.english.rawValue
```

### 5. Startup Behavior

In `tileswmApp.swift` or appropriate initialization:

1. Check database for saved language preference
2. If none, detect system locale via `Locale.current.languageCode`
3. If system locale JSON doesn't exist, fall back to `en.json`
4. Initialize LocalizationService with selected language

## Technical Requirements

### Performance

- Load JSON once at startup/language change
- Cache all strings in Dictionary<String, Any>
- Use computed properties for O(1) lookups
- Profile with Instruments to ensure <10ms language switch
- String interpolation should add negligible overhead (<1ms)

### Error Handling

- Handle missing JSON files gracefully (fall back to en.json)
- Handle missing keys (return key name as fallback)
- Handle mismatched placeholder count (log warning, return formatted string with available args)
- Log errors to DebugStore for troubleshooting
- Validate JSON structure on load

### Code Quality

- No dead code - remove unused strings/functions
- Extract reusable utilities to `/Utils` folder
- Add inline documentation for LocalizationService
- Follow existing code style conventions

### Memory Management

- No retain cycles in LocalizationService observers
- Proper cleanup in deinit methods
- Use weak/unowned references where appropriate
- Test with Memory Graph Debugger

## Success Criteria

- All 🟢 prefixed strings removed from codebase
- 3 locale files created (en, de, es) with complete translations
- No duplicate strings in JSON files
- All combined/interpolated strings correctly handle placeholders
- Runtime language switching works in Settings
- Language preference persists across app restarts
- System locale detection works correctly
- All views update immediately on language change
- Performance: <10ms for language switch
- Zero memory leaks detected
- Code compiles without warnings
- String interpolation works correctly with various data types (String, Int, Double, etc.)

## Files to Modify (Estimated)

### Phase 1: Pre-Localization Fixes (MUST DO FIRST)

- Modify: `Theme.swift` - Add identifier property to WindowConfig
- Modify: `tileswmApp.swift` - Fix window title comparison at line 52
- Modify: `Controllers/SettingsViewController.swift` - Set window identifier
- Modify: `Controllers/OnboardingWindowController.swift` - Set window identifier
- Modify: `Controllers/AboutViewController.swift` - Set window identifier
- Modify: `Views/OnboardingView.swift` - Fix window title comparison at line 254
- Modify: `Views/SettingsView.swift` - Fix window title comparisons at lines 127, 197
- Modify: `Models/UtilityKey.swift` - Refactor rawValue to stable identifiers, update displayName
- Test: Database migration with existing user data

### Phase 2: Localization Infrastructure

- Create: `Services/LocalizationService.swift`
- Create: `Locales/en.json`, `Locales/de.json`, `Locales/es.json`
- Modify: All files with 🟢 strings (see grep results - 50+ occurrences)
- Modify: `Models/AppSettings.swift` or `Global.swift` for persistence
- Modify: `tileswmApp.swift` for initialization
- Modify: Settings view for language switcher UI

## Testing Checklist

- Switch language in Settings - all UI updates
- Restart app - language persists
- Delete language preference - falls back to system locale
- System locale is unsupported - falls back to English
- Missing translation key - displays key name
- Corrupt JSON file - falls back to English + logs error
- **Interpolated strings render correctly with various data types**
- **Placeholder count mismatch handled gracefully (too few/too many args)**
- **Special characters in interpolated values don't break formatting**
- **Empty/nil values in placeholders handled correctly**
- **All business logic works identically regardless of selected language**
- **Utility key activation works with any language selected**
- **Profile switching/activation independent of displayed profile names**
- **Menu actions trigger correctly regardless of menu label language**
- **Enum comparisons use internal values, not display strings**
