# TilesWM Application

TilesWM is a macOS dynamic tiling window manager style menu bar app focused on simple, explicit tile definitions per monitor and fast keyboard / mouse assisted placement.

## Per‑Monitor Coordinate System

TilesWM stores tiles in monitor-local coordinates (0,0 at each display's top-left; size in points). Runtime placement converts these local rects to global using the current display topology (NSScreen/CGDirectDisplayID). Legacy profiles created prior to this change are invalidated automatically and must be recreated.
