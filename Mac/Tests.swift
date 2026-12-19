import Foundation
@main struct Tests {
    static func main(){
        func hand(_ x:Double,_ pinch:Bool=false,_ y:Double=0.4)->Hand {
            let tip = CGPoint(x:x,y:y)
            var points = Array(repeating:tip,count:5)
            points[2].y += 0.2
            points[3].y += 0.2
            points[3].x += 0.15
            points[4].y += 0.1
            if !pinch { points[0].x += 0.14 }
            return Hand(points:points)
        }
        var g = Recognizer()
        func step(_ t:Double,_ h:Hand...)->Motion { g.update(h,t,gain:1) }
        guard case .move = step(0,hand(0.3)),
              case .idle = step(0.1,hand(0.3,true)),
              case .click = step(0.2,hand(0.3)),
              case .idle = step(1,hand(0.3,true)),
              case .idle = step(2,hand(0.6,true)),
              case .move = step(3,hand(0.3)),
              case .idle = step(4,hand(0.3,false,0.44),hand(0.9)),
              case .grab(let anchor) = step(4.12,hand(0.9),hand(0.3,false,0.46)),anchor.y == 0.4,
              case .drag(let p) = step(4.2,hand(0.7,false,0.46),hand(0.9)),p.x>0.6,p.y == 0.4,
              case .idle = step(4.3,hand(0.7)),
              case .release = step(4.45,hand(0.7)),
              case .idle = step(5,hand(0.3)),
              case .resize = step(6,hand(0.3,true),hand(0.6,true)),
              case .resize(_,let big) = step(7,hand(0.3,true),hand(0.9,true)),big>1.9,
              case .resize(_,let small) = step(8,hand(0.3,true),hand(0.45,true)),small<0.6,
              case .release = step(9,hand(0.3)) else { fatalError("Gesture regression") }
        print("Native gestures passed")
    }
}
