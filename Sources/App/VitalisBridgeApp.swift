import SwiftUI

@main
struct VitalisBridgeApp: App {
    @StateObject private var engine = SyncEngine()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(engine)
                .onAppear { engine.start() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                // A conexão BLE continua ativa graças a UIBackgroundModes: bluetooth-central.
                print("Vitalis Bridge em segundo plano")
            }
        }
    }
}
