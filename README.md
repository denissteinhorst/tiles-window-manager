# TilesWM Application

TilesWM is a macOS dynamic tiling window manager style menu bar app focused on simple, explicit tile definitions per monitor and fast keyboard / mouse assisted placement.

## Backup Schema Versioning & Migration Strategy

Backups are JSON files containing profiles plus user settings. To allow safe evolution of the format a `version` field is stored at the root of the backup payload.

### Current Format (version: 3)

```
{
	"version": 3,
	"createdAt": "2025-09-25T10:32:11Z",
	"profiles": [ ... Profile objects ... ],
	"settings": {
		"utilityKey": "Left Shift",
		"debounceDelay": 0.25,
		"profileEditorShortcut": { "keyCode": 39, "modifiersRaw": 1179914, "character": "Ö" },
		"language": "en",
		"isAdvancedDebugEnabled": false,
		"accentColorPreference": "system"
	}
}
```

Notes (v3):

- `accentColorPreference`, `overlayOpacity`, and `tileOverlayOpacity` are stored only once in `settings`.
- Profile entries no longer contain these fields (they are applied globally on restore).
- Older v1 & v2 backups (and legacy `isDebug` key) still restore correctly via adaptive decoding.

### Previous Formats

Version 2: Removed per-profile `accentColorPreference` (still carried per-profile overlay opacities).
Version 1: Contained duplicate `accentColorPreference` per profile (and per-profile overlay opacities).

Older (pre v1) backups were plain arrays of `Profile` objects (no wrapper object). Additionally, builds prior to the rename used the key `isDebug` which now maps to `isAdvancedDebugEnabled` for backward compatibility. The restore process auto-detects which format was provided:

1. Try decode `BackupPayload` (object with `version`).
2. If that fails, try decode `[Profile]` (legacy). No settings are restored in that case.

### Adding Fields (Non-Breaking)

When introducing new optional fields inside `settings` or inside nested models:

- Add the Swift property as `Optional` with a default.
- Bump nothing; keep `version` the same if all existing readers can ignore it.

### Backward-Compatible Changes

Examples: adding an optional field, adding new enum cases.

- Keep `version` the same.
- Ensure decoding supplies sensible defaults.

### Breaking Changes (Requires Version Bump)

Breaking means older app versions would misinterpret data or crash. Examples:

- Renaming/removing existing keys.
- Changing semantic meaning or type of a field (e.g. `debounceDelay` becomes an object).
- Making a previously optional field required.

Steps:

1. Increment `version` integer in `BackupService.makePayload`.
2. Create a new struct `BackupPayloadV2` (do not mutate old one in-place if decoding still needs to read v1).
3. In `restore`, attempt decode in descending order (latest first, then fall back).
4. Provide migration adapters converting older payload structs into the current in‑memory model.
5. Optionally log a migration message via `DebugStore`.

### Suggested Restore Decoding Pseudocode

```swift
// Pseudocode inside restore:
if let v3 = try? decoder.decode(BackupPayloadV3.self, from: data) { migrate(v3) }
else if let v2 = try? decoder.decode(BackupPayloadV2.self, from: data) { migrate(v2) }
else if let v1 = try? decoder.decode(BackupPayload.self, from: data) { apply(v1) }
else if let legacy = try? decoder.decode([Profile].self, from: data) { applyLegacy(legacy) }
else { throw BackupError.unsupported }
```

### Migration Guidelines

- Keep each historical payload struct frozen once released.
- Never repurpose a JSON key for a different meaning.
- Prefer additive design; only bump when absolutely necessary.
- Provide debug log entries to aid user support in case of import issues.

### Testing Checklist for Schema Changes

- Export backup before change -> import after change (should still work).
- Export backup after change -> import in prior version (expect graceful failure or partial, documented fallback).
- Validate new optional fields decode correctly when absent.
- Corrupt / truncated file should yield a single clear error message.

### Future Ideas

- Add checksum or signature field for integrity.
- Provide selective restore (profiles only / settings only).
- Offer compression if payload grows large.

---

This section will evolve as new versions of the schema are introduced.
