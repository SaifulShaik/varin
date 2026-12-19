import Foundation

struct Hand {
    var index, palm: CGPoint
    var pinch: CGFloat
    var pointing: Bool
    init(points p: [CGPoint]) {
        index = p[1]
        palm = p[2]
        let width = max(0.001, p[2].distance(p[3]))
        pinch = p[0].distance(index) / width
        pointing = index.y < p[4].y && index.distance(palm) > p[4].distance(palm)*1.38 && pinch > 0.48
    }
}
extension CGPoint {
    func distance(_ p: CGPoint) -> CGFloat { hypot(x-p.x,y-p.y) }
    func mix(_ p: CGPoint,_ amount: CGFloat) -> CGPoint {
        CGPoint(x:x+(p.x-x)*amount,y:y+(p.y-y)*amount)
    }
}
enum Motion {
    case idle, move(CGPoint), click(CGPoint), grab(CGPoint), drag(CGPoint), release, resize(CGPoint,CGFloat)
}
struct Recognizer {
    var aim: CGPoint?
    var began: Double?
    var origin: CGPoint?
    var anchor: CGPoint?
    var span: CGFloat?
    var locked = false
    var pending: Double?
    var releaseTime: Double?
    var filtered: CGPoint?
    var lost = 0
    mutating func update(_ hands:[Hand], _ time:Double, gain:CGFloat) -> Motion {
        guard let h = hands.min(by:{ $0.palm.distance(origin ?? hands[0].palm) < $1.palm.distance(origin ?? hands[0].palm) }) else {
            lost += 1
            if lost < 3 { return .idle }
            let held = anchor != nil || span != nil
            self = Recognizer()
            return held ? .release : .idle
        }
        lost = 0
        if anchor == nil || hands.count == 2 { origin = h.palm }
        let target = aim ?? h.index
        if locked {
            if hands.count == 1 && h.pinch > 0.55 { locked = false }
            return .idle
        }
        if let base = anchor {
            guard hands.count == 2 && hands.allSatisfy({$0.pointing}) else {
                releaseTime = releaseTime ?? time
                if time-releaseTime! < 0.10 { return .idle }
                self = Recognizer()
                locked = true
                return .release
            }
            releaseTime = nil
            let raw = CGPoint(x:target.x+(h.index.x-base.x)*gain,y:target.y+(h.index.y-base.y)*gain)
            let next = (filtered ?? target).mix(raw,0.83)
            filtered = next
            return .drag(next)
        }
        if hands.count == 2 && hands.allSatisfy({$0.pinch < (span == nil ? 0.36 : 0.56)}) {
            pending = nil
            let d = max(0.04,hands[0].index.distance(hands[1].index))
            span = span ?? d
            aim = target
            return .resize(target,d/span!)
        }
        if span != nil {
            self = Recognizer()
            locked = true
            return .release
        }
        if hands.count == 2 {
            began = nil
            aim = target
            if hands.allSatisfy({$0.pointing}) {
                pending = pending ?? time
                if time-pending! >= 0.10 {
                    anchor = h.index
                    return .grab(target)
                }
            } else { pending = nil }
            return .idle
        }
        pending = nil
        if h.pinch < (began == nil ? 0.35 : 0.55) {
            began = began ?? time
            aim = target
            return .idle
        }
        if let start = began {
            began = nil
            if time-start < 0.5 { return .click(target) }
        }
        let p = target.mix(h.index, target.distance(h.index)<0.012 ? 0.34 : 0.83)
        aim = p
        return .move(p)
    }
}
