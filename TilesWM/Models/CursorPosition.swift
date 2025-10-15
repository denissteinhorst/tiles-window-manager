import Quartz

struct CursorPosition {
    let x: Int
    let y: Int

    var description: String {
        return "{\(x), \(y)}"
    }

    var cgPoint: CGPoint {
        return CGPoint(x: CGFloat(x), y: CGFloat(y))
    }
}
