// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) Denis Steinhorst and TilesWM contributors
// TilesWM is free software; see LICENSE and ADDITIONAL_TERMS for details.

import AppKit

// Alignment tolerance (in screen points) used when comparing monitor edges/centers.
// Allows for minor rounding differences macOS may introduce when displays reconnect.
private let alignmentEpsilon: CGFloat = 1.0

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

private func pairwiseRelation(_ a: CGRect, _ b: CGRect, eps: CGFloat = alignmentEpsilon) -> (HRelation, VRelation) {
    // Horizontal relation: exact edge/center alignments first, else ordering by centers
    let h: HRelation
    if approxEqual(a.minX, b.minX, eps: eps) { h = .leftAligned }
    else if approxEqual(a.maxX, b.maxX, eps: eps) { h = .rightAligned }
    else if approxEqual(a.midX, b.midX, eps: eps) { h = .centerAligned }
    else { h = (a.midX < b.midX) ? .leftOf : .rightOf }

    // Vertical relation: exact edge/center alignments first, else ordering by centers
    let v: VRelation
    if approxEqual(a.maxY, b.maxY, eps: eps) { v = .topAligned }
    else if approxEqual(a.minY, b.minY, eps: eps) { v = .bottomAligned }
    else if approxEqual(a.midY, b.midY, eps: eps) { v = .centerAligned }
    else { v = (a.midY > b.midY) ? .above : .below } // larger midY is visually higher in AppKit

    return (h, v)
}

/// Precise arrangement match for an ordered list of corresponding saved/current rects.
private func pairwiseArrangementMatches(_ pairs: [(saved: CGRect, current: CGRect)]) -> Bool {
    guard pairs.count >= 2 else { return true }
    for i in 0..<(pairs.count - 1) {
        for j in (i + 1)..<pairs.count {
            let sRel = pairwiseRelation(pairs[i].saved, pairs[j].saved)
            let cRel = pairwiseRelation(pairs[i].current, pairs[j].current)
            if sRel != cRel { return false }
        }
    }
    return true
}

@inline(__always)
private func approxEqual(_ a: CGFloat, _ b: CGFloat, eps: CGFloat = 0.5) -> Bool { abs(a - b) < eps }

private func resolutionMatches(screen: NSScreen, monitor: Monitor, eps: CGFloat = 0.5) -> Bool {
    let f = screen.frame
    return approxEqual(f.width, monitor.totalWidth, eps: eps) && approxEqual(f.height, monitor.totalHeight, eps: eps)
}

/// Determine if a profile's saved multi-monitor arrangement matches the current setup precisely.
/// A profile is compatible only when:
/// - The number of connected displays equals the number saved in the profile, and
/// - Each profile monitor can be matched one-to-one to a connected display with the same resolution, and
/// - For multiple monitors, the pairwise arrangement (left/right/center and above/below/center) matches exactly.
func isProfileOrientationCompatible(_ profile: Profile) -> (compatible: Bool, reason: String?) {
    let screens = NSScreen.screens
    let epsilon: CGFloat = 0.5

    // Enforce exact monitor count match
    if screens.count != profile.monitors.count {
        return (false, LocalizationService.shared.string("profile_compatibility.display_count_mismatch", "\(profile.monitors.count)", "\(screens.count)"))
    }

    // Prepare saved rects and candidate screens by resolution
    let savedRects: [CGRect] = profile.monitors.map { m in
        CGRect(x: m.frameX, y: m.frameY, width: m.totalWidth, height: m.totalHeight)
    }

    // Early feasibility check: every monitor must have at least one resolution-matching screen
    for m in profile.monitors {
        if !screens.contains(where: { resolutionMatches(screen: $0, monitor: m, eps: epsilon) }) {
            return (false, LocalizationService.shared.string("profile_compatibility.no_matching_resolution", "\(Int(m.totalWidth))", "\(Int(m.totalHeight))", m.device))
        }
    }

    // Backtracking search for a one-to-one mapping by resolution that also preserves arrangement
    let candidates: [[NSScreen]] = profile.monitors.map { m in
        screens.filter { resolutionMatches(screen: $0, monitor: m, eps: epsilon) }
    }

    // Order monitors by least candidates first to prune search quickly
    let indices = candidates.indices.sorted { candidates[$0].count < candidates[$1].count }
    var used = Set<ObjectIdentifier>()
    var currentMapping = Array<NSScreen?>(repeating: nil, count: profile.monitors.count)

    func dfs(_ k: Int) -> Bool {
        if k == indices.count {
            // Build pairs in original monitor order and validate arrangement
            var pairs: [(saved: CGRect, current: CGRect)] = []
            for idx in profile.monitors.indices {
                guard let scr = currentMapping[idx] else { return false }
                pairs.append((saved: savedRects[idx], current: scr.frame))
            }
            return pairwiseArrangementMatches(pairs)
        }

        let monitorIdx = indices[k]
        for scr in candidates[monitorIdx] {
            let oid = ObjectIdentifier(scr)
            if used.contains(oid) { continue }
            used.insert(oid)
            currentMapping[monitorIdx] = scr

            if dfs(k + 1) { return true }

            currentMapping[monitorIdx] = nil
            used.remove(oid)
        }
        return false
    }

    let ok = dfs(0)
    return ok ? (true, nil) : (false, LocalizationService.shared.string("profile_compatibility.arrangement_mismatch"))
}

// Optional helper to classify a monitor against current setup; useful for UI
enum MonitorAvailabilityStatus { case exact, resolutionOnly, missing }

func monitorAvailabilityStatus(for monitor: Monitor) -> MonitorAvailabilityStatus {
    let screens = NSScreen.screens
    let epsilon: CGFloat = 0.5
    if screens.contains(where: { scr in
        scr.localizedName == monitor.device && resolutionMatches(screen: scr, monitor: monitor, eps: epsilon)
    }) { return .exact }
    if screens.contains(where: { scr in resolutionMatches(screen: scr, monitor: monitor, eps: epsilon) }) { return .resolutionOnly }
    return .missing
}
