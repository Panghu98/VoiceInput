import AppKit
import SwiftUI
import Combine
import VoiceInputCore

enum Counts { static var home = 0, panel = 0, waveform = 0, events = 0 }
final class Host<V: View>: NSHostingView<V> {
    var layouts = 0
    override func layout() {
        layouts += 1
        super.layout()
    }
}
@main
struct PopupCheck {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let suite = "com.panghu.voiceinput.qa.popup.\(UUID())"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.set(true, forKey: OnboardingPreferencesStore.completedKey)
        let model = ApplicationModel(
            localModelStore: LocalModelConfigurationStore(fileURL: root.appendingPathComponent("models.json")),
            historyStore: .init(fileURL: root.appendingPathComponent("history.json")),
            statisticsStore: .init(fileURL: root.appendingPathComponent("statistics.json")),
            modelUsageStore: .init(fileURL: root.appendingPathComponent("usage.json")),
            preferenceStore: .init(defaults: defaults), onboardingStore: .init(defaults: defaults),
            shortcutStore: .init(defaults: defaults),
            diagnosticLog: .init(fileURL: root.appendingPathComponent("diagnostics.log")),
            startsSystemMonitoring: false
        )
        model.prepareForTermination()  // Suppress refreshSetupPermissions on appearance.
        model.benchBegin()
        func attach<V:View>(_ view: Host<V>, _ w:CGFloat, _ h:CGFloat) -> NSWindow {
            let rect = NSRect(x:0,y:0,width:w,height:h)
            let win: NSWindow
            if w == 328 {
                let panel = NSPanel(contentRect: rect, styleMask: [.titled,.fullSizeContentView,.nonactivatingPanel], backing: .buffered, defer: false)
                panel.titleVisibility = .hidden
                panel.titlebarAppearsTransparent = true
                panel.isFloatingPanel = true
                panel.isOpaque = false
                panel.backgroundColor = .clear
                panel.animationBehavior = .none
                win = panel
            } else {
                win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: true)
            }
            view.sizingOptions = []
            view.safeAreaRegions = []
            win.contentView=view
            win.setFrame(rect, display:false)
            view.frame=NSRect(x:0,y:0,width:w,height:h)
            view.layoutSubtreeIfNeeded()
            return win
        }
        let mainHost = Host(rootView:ContentView().environmentObject(model))
        let panelHost = Host(rootView:RecorderPanel().environmentObject(model).padding(20).frame(width:328,height:120))
        let main = attach(mainHost,810,630)
        let panel = attach(panelHost,328,120)
        let token = model.objectWillChange.sink { Counts.events += 1 }
        func tick(_ until:Date) {
            mainHost.layoutSubtreeIfNeeded()
            panelHost.layoutSubtreeIfNeeded()
            RunLoop.main.run(until:until)
        }
        func clear() {
            Counts.events=0; Counts.home=0; Counts.waveform=0; Counts.panel=0
            mainHost.layouts=0; panelHost.layouts=0
        }
        tick(Date().addingTimeInterval(0.25))
        for _ in 0..<10 {
            model.benchLevel(0.25)
            tick(Date().addingTimeInterval(0.02))
        }
        func report(_ phase:String,_ start:UInt64) {
            let cpu=Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e6
            print(phase,"publications",Counts.events,"home_body",Counts.home,"panel_body",Counts.panel,"wave_body",Counts.waveform,"main_layout",mainHost.layouts,"overlay_layout",panelHost.layouts,"cpu_ms",String(format:"%.3f",cpu))
        }
        for _ in 0..<3 {
            clear()
            let t=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            let start=Date()
            for i in 0..<100 {
                model.benchLevel(0.03 + Double(i * 23 % 90) / 100.0)
                tick(start.addingTimeInterval(Double(i+1)*0.02))
            }
            report("recording",t)
        }
        func interval(_ phase:String,_ duration:Double, _ action: () -> Void) {
            clear()
            let t = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            let wall = Date()
            action()
            tick(wall.addingTimeInterval(duration))
            report(phase,t)
            print(phase,"wall_ms", Int(Date().timeIntervalSince(wall)*1000))
        }
        interval("contraction",0.30) {model.benchProcessing()}
        clear()
        let t=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let t0=Date()
        for i in 1...50 {tick(t0.addingTimeInterval(Double(i)*0.020))}
        print("processing wall_ms",Int(Date().timeIntervalSince(t0)*1000))
        report("processing",t)
        print("duration_ms",model.benchFinish())
        interval("completion",0.55) {model.benchDone()}
        interval("idle",0.40) {}
        print("returned_idle",model.recorderState == .idle)
        token.cancel()
        precondition(!app.isActive && !main.isVisible && !panel.isVisible)
    }
}
