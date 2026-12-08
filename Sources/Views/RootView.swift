import SwiftUI

struct RootView: View {
    @EnvironmentObject private var engine: SyncEngine

    var body: some View {
        TabView {
            RingView()
                .tabItem { Label("Anel", systemImage: "circle.dashed") }
            LogView()
                .tabItem { Label("Registro", systemImage: "list.bullet.rectangle") }
            SettingsView()
                .tabItem { Label("Ajustes", systemImage: "gearshape") }
        }
        .tint(.teal)
    }
}
