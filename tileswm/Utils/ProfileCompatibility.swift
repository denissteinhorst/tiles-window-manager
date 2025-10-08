import AppKit

// NOTE: We now enforce precise arrangement matching using exact pairwise relations.
// No near-aligned tolerance or epsilon is used.

private struct MonitorFrameInfo {
    let name: String
    let frame: CGRect
}

private func screenFrameInfo() -> [String: CGRect] {
    var map: [String: CGRect] = [:]
    for s in NSScreen.screens { map[s.localizedName] = s.frame }
    return map
}

private func profileFrameInfo(_ profile: Profile) -> [String: CGRect] {
    var map: [String: CGRect] = [:]
    for m in profile.monitors {
        let rect = CGRect(x: m.frameX, y: m.frameY, width: m.totalWidth, height: m.totalHeight)
        map[m.device] = rect
    }
    return map
}

private enum HRelation: Equatable { case leftAligned, rightAligned, centerAligned, leftOf, rightOf }
private enum VRelation: Equatable { case topAligned, bottomAligned, centerAligned, above, below }

private func pairwiseRelation(_ a: CGRect, _ b: CGRect) -> (HRelation, VRelation) {
    // Horizontal relation: exact edge/center alignments first, else ordering by centers
    let h: HRelation
    if a.minX == b.minX { h = .leftAligned }
    else if a.maxX == b.maxX { h = .rightAligned }
    else if a.midX == b.midX { h = .centerAligned }
    else { h = (a.midX < b.midX) ? .leftOf : .rightOf }

    // Vertical relation: exact edge/center alignments first, else ordering by centers
    let v: VRelation
    if a.maxY == b.maxY { v = .topAligned }
    else if a.minY == b.minY { v = .bottomAligned }
    else if a.midY == b.midY { v = .centerAligned }
    else { v = (a.midY > b.midY) ? .above : .below } // larger midY is visually higher in AppKit

    return (h, v)
}

/// Precise arrangement match: all pairwise relations must be identical between saved and current geometry.
private func pairwiseArrangementMatches(saved: [String: CGRect], current: [String: CGRect], names: Set<String>) -> Bool {
    let list = Array(names)
    guard list.count >= 2 else { return true }
    for i in 0..<(list.count - 1) {
        for j in (i + 1)..<list.count {
            let a = list[i], b = list[j]
            guard let sA = saved[a], let sB = saved[b], let cA = current[a], let cB = current[b] else { continue }
            let sRel = pairwiseRelation(sA, sB)
            let cRel = pairwiseRelation(cA, cB)
            if sRel != cRel { return false }
        }
    }
    return true
}

/// Determine if a profile's saved multi-monitor arrangement matches the current setup precisely.
/// Only monitors present now (matching by localizedName) are considered. Single-monitor profiles are always compatible.
/// Returns false when any pairwise relation (left/right/center or above/below/center) differs.
func isProfileOrientationCompatible(_ profile: Profile) -> (compatible: Bool, reason: String?) {
    // First, check if each saved monitor is at least represented by an exact-name match or a resolution-only match.
    // If any saved monitor has neither, the profile is unavailable.
    let screens = NSScreen.screens
    let epsilon: CGFloat = 0.5
    for m in profile.monitors {
        let hasExact = screens.contains { $0.localizedName == m.device }
        let hasResolution = screens.contains { scr in
            let f = scr.frame
            return abs(f.width - m.totalWidth) < epsilon && abs(f.height - m.totalHeight) < epsilon
        }
        if !hasExact && !hasResolution { // missing entirely
            return (false, "🟢Disabled: no connected display matches saved monitor ‘\(m.device)’ by name or resolution")
        }
    }

    // If we have two or more exact-name matches, enforce precise pairwise arrangement among those exact matches only.
    let currentByName = screenFrameInfo()
    let savedByName = profileFrameInfo(profile)
    let commonNames = Set(savedByName.keys).intersection(currentByName.keys)
    if commonNames.count <= 1 { return (true, nil) }
    let matches = pairwiseArrangementMatches(saved: savedByName, current: currentByName, names: commonNames)
    return matches ? (true, nil) : (false, "🟢Disabled due to different arrangement among matched displays")
}

// Optional helper to classify a monitor against current setup; useful for UI
enum MonitorAvailabilityStatus { case exact, resolutionOnly, missing }

func monitorAvailabilityStatus(for monitor: Monitor) -> MonitorAvailabilityStatus {
    let screens = NSScreen.screens
    if screens.contains(where: { $0.localizedName == monitor.device }) { return .exact }
    let epsilon: CGFloat = 0.5
    if screens.contains(where: { scr in
        let f = scr.frame
        return abs(f.width - monitor.totalWidth) < epsilon && abs(f.height - monitor.totalHeight) < epsilon
    }) { return .resolutionOnly }
    return .missing
}
