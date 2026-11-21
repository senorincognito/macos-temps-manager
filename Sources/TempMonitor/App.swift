import SwiftUI

@main
struct TempMonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var monitor = Monitor()
    @StateObject private var procs = ProcessMonitor()
    @StateObject private var login = LoginItem()

    init() {
        // Makes the window appear with a Dock icon even when run via `swift run`.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        Window("Temp Monitor", id: "main") {
            ContentView().environmentObject(monitor).environmentObject(procs)
                .onAppear { procs.start() }
        }
        MenuBarExtra {
            MenuBarView().environmentObject(monitor).environmentObject(procs).environmentObject(login)
        } label: {
            let hot = monitor.hottest
            let pw = monitor.systemPower
            Image(nsImage: MenuBarBadge.image(
                [.init(text: hot.map { String(format: "%.0f°", $0.value) } ?? "–°",
                       color: hot.map { TempLevel.of($0.value).nsColor })]
                + (pw.map { [.init(text: String(format: "%.0fW", $0.value), color: PowerLevel.of($0.value).nsColor)] } ?? [])))
        }
    }
}
