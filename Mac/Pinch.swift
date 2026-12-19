import SwiftUI
import AVFoundation
import Vision
import ApplicationServices

final class Tracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    // Attach once, before any capture configuration or start/stop operations.
    let preview: AVCaptureVideoPreviewLayer
    override init() {
        preview = AVCaptureVideoPreviewLayer(session:session)
        super.init()
        preview.videoGravity = .resizeAspect
    }
    let queue = DispatchQueue(label:"pinch.camera",qos:.userInteractive)
    var receive: (([Hand], [CGPoint])->Void)?
    let request = VNDetectHumanHandPoseRequest()
    func start(_ failure:@escaping ()->Void) {
        queue.async { [self] in
            if session.inputs.isEmpty {
                guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.unspecified) ?? AVCaptureDevice.default(for:.video),
                      let input = try? AVCaptureDeviceInput(device:device),
                      session.canAddInput(input) else { failure(); return }
                session.sessionPreset = .vga640x480
                session.addInput(input)
                let out = AVCaptureVideoDataOutput()
                out.alwaysDiscardsLateVideoFrames = true
                out.setSampleBufferDelegate(self,queue:queue)
                guard session.canAddOutput(out) else { failure(); return }
                session.addOutput(out)
                if let c = preview.connection, c.isVideoMirroringSupported {
                    c.automaticallyAdjustsVideoMirroring = false
                    c.isVideoMirrored = true
                }
                request.maximumHandCount = 2
            }
            session.startRunning()
            if !session.isRunning { failure() }
        }
    }
    func stop() { queue.async { self.session.stopRunning() } }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        let handler = VNImageRequestHandler(cmSampleBuffer:sampleBuffer,orientation:.up,options:[:])
        do { try handler.perform([request]) } catch { receive?([],[]); return }
        var dots = [CGPoint]()
        let hands = (request.results ?? []).compactMap { obs -> Hand? in
            let joints:[VNHumanHandPoseObservation.JointName] = [.thumbTip,.indexTip,.indexMCP,.littleMCP,.indexPIP]
            let points = joints.compactMap { key -> CGPoint? in
                guard let p = try? obs.recognizedPoint(key), p.confidence > 0.18 else { return nil }
                return CGPoint(x:1-p.location.x,y:1-p.location.y)
            }
            dots += points.prefix(2)
            return points.count == joints.count ? Hand(points:points) : nil
        }
        receive?(hands,dots)
    }
}

class Controller: ObservableObject {
    let tracker = Tracker()
    @Published var active = false
    @Published var live = false
    @Published var status = "Camera off"
    @Published var dots = [CGPoint]()
    @Published var gain = 1.4
    @Published var issue = ""
    var engine = Recognizer()
    var held = false
    var last = CGPoint.zero
    var window: AXUIElement?
    var original = CGSize.zero
    var monitors = [Any]()
    var watchdog: Timer?
    var reportTime = 0.0
    var frames = 0, grabs = 0, drags = 0, drops = 0, peak = 0
    let practiceTest = CommandLine.arguments.contains("--practice-test")
    func report(_ message:String) {
        guard practiceTest else { return }
        let url = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(".swift-cache/practice.txt")
        try? message.write(to:url,atomically:true,encoding:.utf8)
    }
    var moves = 0
    var verifiedMoves = 0
    var awaitingMove = false
    var frameTime = 0.0
    init(){
        if practiceTest {
            DispatchQueue.main.async {
                self.report("Requesting camera access")
                self.start()
                DispatchQueue.main.asyncAfter(deadline:.now()+180) { if !self.live { self.stop() } }
            }
        }
        tracker.receive = { [weak self] hands,dots in
            let timestamp = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async {
                if ProcessInfo.processInfo.systemUptime-timestamp < 0.09 { self?.process(hands,dots) }
            }
        }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown,handler:{ [weak self] e in
            if e.keyCode == 53 { self?.stop() }
            return e
        }) { monitors.append(monitor) }
        NotificationCenter.default.addObserver(self,selector:#selector(stop),name:NSApplication.willTerminateNotification,object:nil)
    }
    func start(){
        issue = ""
        AVCaptureDevice.requestAccess(for:.video){ ok in
            DispatchQueue.main.async { [self] in
                guard ok else { report("Camera permission denied"); issue = "Allow Camera access in System Settings → Privacy & Security."; return }
                active = true
                status = "Looking for hands"
                tracker.start { DispatchQueue.main.async { self.stop(); self.issue = "Camera unavailable. Check the camera connection." } }
                frameTime = ProcessInfo.processInfo.systemUptime
                watchdog = Timer.scheduledTimer(withTimeInterval:0.35,repeats:true){ [weak self] _ in
                    guard let self, ProcessInfo.processInfo.systemUptime-self.frameTime > 1 else { return }
                    self.reset(); self.status = "Waiting for camera"
                }
            }
        }
    }
    func toggleControl(){
        reset()
        if live { live = false; return }
        guard CGPreflightPostEventAccess() || CGRequestPostEventAccess() else {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
            issue = "Mouse access blocked. Enable Pinch in Accessibility, then click Enable Mac control."
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            return
        }
        if monitors.count < 2, let monitor = NSEvent.addGlobalMonitorForEvents(matching:.keyDown,handler:{ [weak self] e in
            if e.keyCode == 53 { self?.stop() }
        }) { monitors.append(monitor) }
        issue = ""
        live = true
    }
    @objc func stop(){
        reset(); active = false; live = false; dots = []; status = "Camera off"
        watchdog?.invalidate()
        tracker.stop()
    }
    func reset(){
        if held { mouse(.leftMouseUp,last) }
        held = false; window = nil; engine = Recognizer()
    }
    func mouse(_ kind:CGEventType,_ p:CGPoint){
        if kind == .mouseMoved {
            moves += 1
            awaitingMove = true
        }
        last = p
        let event = CGEvent(mouseEventSource:nil,mouseType:kind,mouseCursorPosition:p,mouseButton:.left)
        if kind == .leftMouseDown || kind == .leftMouseUp { event?.setIntegerValueField(.mouseEventClickState,value:1) }
        event?.post(tap:.cghidEventTap)
    }
    func map(_ p:CGPoint)->CGPoint {
        let top = NSScreen.screens.first?.frame.height ?? 0
        let displays = NSScreen.screens.map { s in
            CGRect(x:s.frame.minX,y:top-s.frame.maxY,width:s.frame.width,height:s.frame.height)
        }
        let rect = displays.reduce(CGRect.null){$0.union($1)}
        let x = rect.midX+(p.x-0.5)*gain*rect.width
        let y = rect.midY+(p.y-0.5)*gain*rect.height
        let point = CGPoint(x:x,y:y)
        return displays.map { r in CGPoint(x:min(max(x,r.minX),r.maxX-1),y:min(max(y,r.minY),r.maxY-1)) }
            .min { $0.distance(point)<$1.distance(point) } ?? point
    }
    func resize(_ p:CGPoint,_ scale:CGFloat){
        if window == nil {
            var item:AXUIElement?
            var value:CFTypeRef?
            guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),Float(p.x),Float(p.y),&item) == .success,
                  let item, AXUIElementCopyAttributeValue(item,kAXWindowAttribute as CFString,&value) == .success,
                  let win = value else { status = "Point inside a window"; return }
            let target = win as! AXUIElement
            guard AXUIElementCopyAttributeValue(target,kAXSizeAttribute as CFString,&value) == .success,
                  let size = value, AXValueGetValue(size as! AXValue,.cgSize,&original) else { return }
            window = target
        }
        var size = CGSize(width:max(280,original.width*scale),height:max(180,original.height*scale))
        if let win = window, let value = AXValueCreate(.cgSize,&size),
           AXUIElementSetAttributeValue(win,kAXSizeAttribute as CFString,value) != .success { status = "Window can’t resize" }
    }
    func process(_ hands:[Hand],_ markers:[CGPoint]){
        guard active else { return }
        frameTime = ProcessInfo.processInfo.systemUptime
        frames += 1
        peak = max(peak,hands.count)
        if awaitingMove {
            if let actual = CGEvent(source:nil)?.location, actual.distance(last) < 3 { verifiedMoves += 1 }
            awaitingMove = false
        }
        if frameTime-reportTime >= 1 {
            let allowed = CGPreflightPostEventAccess()
            if live && !allowed {
                reset()
                live = false
                issue = "Mouse access was revoked. Click Enable Mac control to reconnect."
            } else if allowed && issue.hasPrefix("Mouse access") {
                issue = "Access granted. Click Enable Mac control to start."
            }
            report("Displays \(NSScreen.screens.count), accessibility \(AXIsProcessTrusted()), post \(allowed), moves \(moves), verified \(verifiedMoves), live \(live), frames/s \(frames), peak hands \(peak), grabs \(grabs), drag frames \(drags), drops \(drops)")
            reportTime = frameTime
            frames = 0
        }
        dots = markers
        switch engine.update(hands,frameTime,gain:1) {
        case .idle:
            if hands.isEmpty { status = "Looking for hands" }
            else if hands.count > 1 && !held { status = "Use one hand to aim" }
            else if engine.began != nil { status = "Pinching" }
        case .move(let p):
            if status != "Pointing" { status = "Pointing" }
            if live { mouse(.mouseMoved,map(p)) }
        case .click(let p):
            status = "Click"
            if live { mouse(.leftMouseDown,map(p)); mouse(.leftMouseUp,last) }
        case .grab(let p):
            grabs += 1; status = "Grabbed"
            if live { held = true; mouse(.leftMouseDown,map(p)) }
        case .drag(let p):
            drags += 1; if status != "Dragging" { status = "Dragging" }
            if live && held { mouse(.leftMouseDragged,map(p)) }
        case .release:
            if status == "Dragging" || held { drops += 1 }
            if held { mouse(.leftMouseUp,last) }
            held = false; window = nil; status = "Released"
        case .resize(let p,let factor):
            status = "Resize · \(Int(factor*100))%"
            if live && AXIsProcessTrusted() { resize(map(p),factor) }
        }
    }
}

struct Feed: NSViewRepresentable {
    var preview: AVCaptureVideoPreviewLayer
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        v.layer = preview
        return v
    }
    func updateNSView(_ v:NSView,context:Context) {}

}
let mint = Color(red:0.42,green:0.97,blue:0.8)
let iris = Color(red:0.62,green:0.56,blue:1)
struct Dashboard: View {
    @ObservedObject var c:Controller
    func gesture(_ symbol:String,_ name:String,_ tip:String) -> some View {
        HStack(spacing:14){
            Image(systemName:symbol).font(.system(size:20)).foregroundStyle(iris).frame(width:40,height:40).background(iris.opacity(0.12),in:RoundedRectangle(cornerRadius:12))
            VStack(alignment:.leading,spacing:4){
                Text(name).font(.headline)
                Text(tip).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:22){
            HStack {
                Image(systemName:"hand.pinch.fill").font(.largeTitle).foregroundStyle(mint)
                Text("Pinch").font(.system(size:29,weight:.bold,design:.rounded))
                Spacer()
                Label("Local · \(NSScreen.screens.count) displays",systemImage:"lock.fill").foregroundStyle(.secondary)
                Text("ESC   Stop").font(.caption.bold()).padding(8).background(.white.opacity(0.09),in:Capsule())
            }
            HStack(alignment:.top,spacing:28){
                VStack(spacing:16){
                    ZStack {
                        RadialGradient(colors:[iris.opacity(0.38),Color(red:0.09,green:0.095,blue:0.16)],center:.center,startRadius:0,endRadius:250)
                        if c.active {
                            Feed(preview:c.tracker.preview)
                            Canvas { ctx,size in
                                for p in c.dots {
                                    ctx.fill(Path(ellipseIn:CGRect(x:p.x*size.width-5,y:p.y*size.height-5,width:10,height:10)),with:.color(mint))
                                }
                            }
                        } else {
                            ForEach(1...4,id:\.self){ n in Circle().stroke(iris.opacity(0.28),lineWidth:1).frame(width:CGFloat(n*66+68)) }
                            VStack(spacing:16) {
                                Image(systemName:"hand.raised.fill").font(.system(size:72)).foregroundStyle(.linearGradient(colors:[.white,mint],startPoint:.top,endPoint:.bottom))
                                Text("Raise a hand to begin").font(.title3.bold())
                                Text("Start the camera to practice").foregroundStyle(.secondary)
                            }
                        }
                        VStack {
                            HStack {
                                Label(c.live ? "Live control" : "Practice",systemImage:"circle.fill").font(.caption.bold()).foregroundStyle(c.live ? mint : .white).padding(10).background(.black.opacity(0.55),in:Capsule())
                                Spacer()
                            }
                            Spacer()
                            Text(c.status).font(.headline).padding(10).background(.black.opacity(0.6),in:Capsule())
                        }.padding(14)
                    }.frame(width:464,height:348).clipShape(RoundedRectangle(cornerRadius:22))
                    HStack {
                        Button { c.active ? c.stop() : c.start() } label:{
                            Label(c.active ? "Stop camera":"Start camera",systemImage:c.active ? "video.slash.fill":"video.fill").frame(maxWidth:.infinity).padding(13).background(c.active ? Color.white.opacity(0.1):mint,in:Capsule()).foregroundStyle(c.active ? .white : .black)
                        }
                        Button { c.toggleControl() } label:{
                            Text(c.live ? "Return to practice":"Enable Mac control").frame(maxWidth:.infinity).padding(13).background(c.active ? mint : .white.opacity(0.08),in:Capsule()).foregroundStyle(c.active ? .black : .gray)
                        }.disabled(!c.active)
                    }.buttonStyle(.plain).font(.headline)
                }
                VStack(alignment:.leading,spacing:19){
                    Text("Gestures").font(.title2.bold())
                    gesture("hand.point.up.left.fill","Point","Move your index finger to aim.")
                    gesture("hand.tap.fill","Click","Briefly pinch thumb and index.")
                    gesture("hand.raised.fill","Grab & move","Aim with one index. Raise the other to grab. Lower it to drop.")
                    gesture("arrow.up.left.and.arrow.down.right","Resize","Pinch with both hands and change the distance between them.")
                    Divider()
                    HStack { Text("Pointer speed"); Spacer();Text(String(format:"%.1f×",c.gain)).foregroundStyle(mint) }
                    Slider(value:$c.gain,in:1...2.5,step:0.1).tint(mint)
                }.frame(width:260)
            }
            Text(c.issue.isEmpty ? "To move a browser tab, grab its title and pull it down out of the tab bar, then across to another display." : c.issue).foregroundStyle(c.issue.isEmpty ? Color.secondary : .orange).frame(width:750,alignment:.leading)
        }.padding(30).background(Color(red:0.065,green:0.072,blue:0.10)).preferredColorScheme(.dark)
    }
}
@main struct PinchApp:App {
    @StateObject var controller = Controller()
    var body:some Scene {
        Window("Pinch",id:"main"){ Dashboard(c:controller) }.windowResizability(.contentSize)
        MenuBarExtra("Pinch",systemImage:"hand.raised.fill"){
            MenuContent(c:controller)
        }
    }
}
struct MenuContent:View {
    @ObservedObject var c:Controller
    @Environment(\.openWindow) var open
    var body:some View {
        Text(c.status)
        Button("Show Pinch"){ open(id:"main"); NSApp.activate(ignoringOtherApps:true) }
        Button(c.active ? "Stop camera":"Start practice"){ c.active ? c.stop():c.start() }
        if c.active { Button(c.live ? "Pause control":"Enable Mac control"){c.toggleControl()} }
        Divider()
        Button("Quit Pinch"){ c.stop(); NSApp.terminate(nil) }
    }
}
