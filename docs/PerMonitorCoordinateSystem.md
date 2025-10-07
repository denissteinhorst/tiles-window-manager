# Per-Monitor Coordinate System

TilesWM now stores tile geometry in per-monitor LOCAL coordinates. Each monitor has its own (0,0) origin at its top-left, with width/height equal to the logical resolution of that display (pixels divided by backing scale factor).

Key points:

- Monitor detection uses NSScreen + CGDirectDisplayID and CGDisplayBounds for correct global positioning even with rotated screens.
- At runtime, we convert between global and local coordinates using MonitorManager and per-monitor helpers.
- UI preview and editing operates purely in monitor-local coordinates (no drift when displays are offset).
- Window placement converts the local tile rectangle back to global before sending to AX APIs.

Edge cases handled:

- Negative global origins (external screens above/left of the primary).
- Display add/remove via NSApplication.didChangeScreenParametersNotification.
- Rare overlaps: first-matching monitor is chosen when hit-testing global points.

Migration:

- Pre-existing profiles that stored global coordinates are not compatible. The app will treat them as legacy and you should recreate profiles.
