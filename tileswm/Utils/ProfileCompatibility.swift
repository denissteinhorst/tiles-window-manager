import AppKit

// Orientation category (portrait vs landscape) retained for future use if needed
private enum DisplayOrientation: Equatable { case landscape, portrait }
private func orientationFor(width: CGFloat, height: CGFloat) -> DisplayOrientation { height > width ? .portrait : .landscape }

// Vertical layout anchor of a multi-monitor arrangement
private enum VerticalAlignmentAnchor: Equatable { case top, bottom, center, none }

private func approxEqual(_ a: CGFloat, _ b: CGFloat, eps: CGFloat = 2.0) -> Bool { abs(a - b) <= eps }

private struct MonitorFrameInfo {
    let name: String
    let frame: CGRect
}

private func verticalAnchor(for frames: [MonitorFrameInfo]) -> VerticalAlignmentAnchor {
    guard frames.count >= 2 else { return .none }
    let tops = frames.map { $0.frame.maxY }
    let bottoms = frames.map { $0.frame.minY }
    let centers = frames.map { $0.frame.midY }
    let allApproxEqual: ([CGFloat]) -> Bool = { vals in
        guard let first = vals.first else { return true }
        return vals.allSatisfy { approxEqual($0, first) }
    }
    if allApproxEqual(tops) { return .top }
    if allApproxEqual(bottoms) { return .bottom }
    if allApproxEqual(centers) { return .center }
    return .none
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

/// Compare relative left-to-right ordering of monitors by their horizontal centers.
/// Returns true if, for all clearly separable pairs, the ordering sign matches between saved and current.
private func horizontalOrderingMatches(saved: [String: CGRect], current: [String: CGRect], names: Set<String>, eps: CGFloat = 3.0) -> Bool {
    let list = Array(names)
    guard list.count >= 2 else { return true }
    for i in 0..<(list.count - 1) {
        for j in (i + 1)..<list.count {
            let a = list[i], b = list[j]
            guard let sA = saved[a], let sB = saved[b], let cA = current[a], let cB = current[b] else { continue }
            let sdx = sA.midX - sB.midX
            let cdx = cA.midX - cB.midX
            // Only compare if both have a clear horizontal separation beyond epsilon to avoid ties
            if abs(sdx) > eps && abs(cdx) > eps {
                let sLeftToRight = sdx < 0
                let cLeftToRight = cdx < 0
                if sLeftToRight != cLeftToRight { return false }
            }
        }
    }
    return true
}

/// Determine if a profile's saved multi-monitor vertical alignment (top/bottom/center) matches the current setup.
/// Only monitors present now (matching by localizedName) are considered. Single-monitor profiles are always compatible.
/// Returns false when anchors differ to prevent accidental activation of mismatched arrangements.
func isProfileOrientationCompatible(_ profile: Profile) -> (compatible: Bool, reason: String?) {
    let currentByName = screenFrameInfo()
    let savedByName = profileFrameInfo(profile)
    // Build comparable lists using only monitors that exist now
    let commonNames = Set(savedByName.keys).intersection(currentByName.keys)
    if commonNames.count <= 1 { return (true, nil) }
    let savedFrames = commonNames.compactMap { name in savedByName[name].map { MonitorFrameInfo(name: name, frame: $0) } }
    let currentFrames = commonNames.compactMap { name in currentByName[name].map { MonitorFrameInfo(name: name, frame: $0) } }

    // First ensure left/right order consistency. If monitors have been swapped horizontally, mark as incompatible.
    if !horizontalOrderingMatches(saved: savedByName, current: currentByName, names: commonNames) {
        return (false, "Disabled due to different display order")
    }

    // Compute vertical anchors in AppKit coordinates (bottom-left origin)
    let savedAnchor = verticalAnchor(for: savedFrames)
    let currentAnchor = verticalAnchor(for: currentFrames)

    if savedAnchor == .none || currentAnchor == .none {
        // Fallback: if explicit anchor not detected, compare pairwise relative top-vs-bottom relationship
        // For each common monitor, compute whether its top aligns closer than its bottom to a reference monitor
        // and compare pattern equality.
        guard let refName = commonNames.first,
              let savedRef = savedByName[refName], let currentRef = currentByName[refName] else {
            return (true, nil)
        }
        var mismatched = false
        for name in commonNames {
            guard let s = savedByName[name], let c = currentByName[name] else { continue }
            let savedTopDelta = abs((s.maxY) - (savedRef.maxY))
            let savedBottomDelta = abs((s.minY) - (savedRef.minY))
            let currentTopDelta = abs((c.maxY) - (currentRef.maxY))
            let currentBottomDelta = abs((c.minY) - (currentRef.minY))
            let savedTopAligned = savedTopDelta <= savedBottomDelta
            let currentTopAligned = currentTopDelta <= currentBottomDelta
            if savedTopAligned != currentTopAligned { mismatched = true; break }
        }
        return mismatched ? (false, "Disabled due to different display alignment") : (true, nil)
    }

    if savedAnchor != currentAnchor {
        return (false, "Disabled due to different display alignment")
    }
    return (true, nil)
}
