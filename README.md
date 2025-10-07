# TilesWM Application

TilesWM is a macOS dynamic tiling window manager style menu bar app focused on simple, explicit tile definitions per monitor and fast keyboard / mouse assisted placement.

## Backup Schema (Unified Version 1)

Backups serialize all profiles plus a single global settings object. The format is intentionally minimal and stable. Keys are emitted in strict alphabetical order via the encoder's `.sortedKeys` option for deterministic diffs and readability.

Example (truncated monitors arrays for brevity):

```
{
	"createdAt" : "2025-09-25T10:32:11Z",
	"profiles" : [
		{
			"id" : "...UUID...",
			"isActive" : true,
			"monitors" : [ /* monitor objects */ ],
			"name" : "Default",
			"order" : 0
		}
	],
	"settings" : {
		"accentColorPreference" : "system",
		"debounceDelay" : 0.25,
		"isAdvancedDebugEnabled" : false,
		"isBasicDebugEnabled" : false,
		"language" : "en",
		"overlayOpacity" : 0.4,
		"profileManagerShortcut" : { "character": "Ö", "keyCode": 39, "modifiersRaw": 1179914 },
		"tileOverlayOpacity" : 0.15,
		"utilityKey" : "Left Shift"
	},
	"version" : 1
}
```

Notes:

- `accentColorPreference`, `overlayOpacity`, and `tileOverlayOpacity` are stored once and applied to all profiles on restore.
- Per‑profile duplicates of these values are intentionally omitted to keep the payload concise.
- A legacy fallback still supports importing an old plain array of `Profile` objects (no wrapper). In that case only profiles are restored (no settings).
- The historical key `isDebug` (if present in older backups) is still accepted during import and maps to `isAdvancedDebugEnabled`.

Adding new optional settings or profile fields that older versions can ignore does not require a version bump. Only incompatible, breaking structural changes should increment `version`.

## Per‑Monitor Coordinate System

TilesWM stores tiles in monitor-local coordinates (0,0 at each display's top-left; size in points). Runtime placement converts these local rects to global using the current display topology (NSScreen/CGDirectDisplayID). Legacy profiles created prior to this change are invalidated automatically and must be recreated.
