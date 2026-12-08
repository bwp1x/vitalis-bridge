import SwiftUI

struct RingView: View {
    @EnvironmentObject private var engine: SyncEngine

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    connectionCard
                    metricsGrid
                    measurementCard
                    if !engine.ble.isConnected { scanSection }
                    syncCard
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Vitalis Bridge")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: Conexão

    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(statusColor.opacity(0.15))
                    Image(systemName: "circle.dashed")
                        .font(.title2)
                        .foregroundStyle(statusColor)
                }
                .frame(width: 48, height: 48)

                VStack(alignment: .leading, spacing: 2) {
                    Text(engine.ble.connectedName ?? "Nenhum anel conectado")
                        .font(.headline)
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if let battery = engine.battery {
                    Label("\(battery)%", systemImage: batterySymbol(battery))
                        .font(.footnote.weight(.semibold))
                }
            }

            if let firmware = engine.firmware {
                Text("Firmware \(firmware)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    if engine.ble.isConnected {
                        engine.ble.disconnect()
                    } else {
                        engine.ble.startScan()
                    }
                } label: {
                    Text(engine.ble.isConnected ? "Desconectar" : "Buscar anel")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)

                if engine.ble.isScanning {
                    ProgressView()
                }
            }

            if let error = engine.ble.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(.secondarySystemGroupedBackground)))
    }

    private var statusText: String {
        switch engine.ble.bluetoothState {
        case .poweredOff: return "Bluetooth desligado"
        case .unauthorized: return "Permissão de Bluetooth negada"
        case .unsupported: return "Bluetooth não suportado"
        default: break
        }
        if engine.ble.isReady { return "Conectado e sincronizando" }
        if engine.ble.isConnected { return "Conectado — preparando sensores" }
        if engine.ble.isScanning { return "Procurando anéis por perto..." }
        return "Desconectado"
    }

    private var statusColor: Color {
        if engine.ble.isReady { return .green }
        if engine.ble.isConnected { return .orange }
        return .secondary
    }

    private func batterySymbol(_ percent: Int) -> String {
        switch percent {
        case 0..<15: return "battery.0"
        case 15..<40: return "battery.25"
        case 40..<70: return "battery.50"
        default: return "battery.100"
        }
    }

    // MARK: Métricas

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            MetricCard(title: "Frequência cardíaca",
                       value: engine.heartRate.map { "\(Int($0.value))" } ?? "—",
                       unit: "bpm",
                       systemImage: "heart.fill",
                       tint: .pink)
            MetricCard(title: "Oxigênio",
                       value: engine.spo2.map { "\(Int($0.value))" } ?? "—",
                       unit: "%",
                       systemImage: "drop.fill",
                       tint: .blue)
            MetricCard(title: "Passos hoje",
                       value: "\(engine.steps)",
                       unit: "passos",
                       systemImage: "figure.walk",
                       tint: .green)
            MetricCard(title: "Distância",
                       value: String(format: "%.2f", engine.distanceKm),
                       unit: "km",
                       systemImage: "map.fill",
                       tint: .orange)
            MetricCard(title: "Energia ativa",
                       value: "\(engine.activeKcal)",
                       unit: "kcal",
                       systemImage: "flame.fill",
                       tint: .red)
            MetricCard(title: "Bateria do anel",
                       value: engine.battery.map { "\($0)" } ?? "—",
                       unit: "%",
                       systemImage: "bolt.fill",
                       tint: .yellow)
        }
    }

    // MARK: Medição

    private var measurementCard: some View {
        SectionCard(title: "Medição ao vivo") {
            if let measuring = engine.measuring {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Medindo \(measuring.lowercased())...")
                        .font(.footnote)
                }
            }
            HStack(spacing: 10) {
                Button("Medir FC agora") {
                    Task { await engine.measure(.heartRate) }
                }
                .buttonStyle(.bordered)
                .disabled(!engine.ble.isReady || engine.measuring != nil)

                Button("Medir SpO₂") {
                    Task { await engine.measure(.spo2) }
                }
                .buttonStyle(.bordered)
                .disabled(!engine.ble.isReady || engine.measuring != nil)
            }
            Text("FC a cada 2 minutos · SpO₂ a cada 15 minutos (ajustável em Ajustes).")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Busca

    private var scanSection: some View {
        SectionCard(title: "Anéis encontrados") {
            if engine.ble.discovered.isEmpty {
                Text(engine.ble.isScanning ? "Procurando..." : "Toque em \"Buscar anel\" para procurar dispositivos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(engine.ble.discovered) { ring in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ring.name).font(.subheadline.weight(.medium))
                            Text("\(ring.rssi) dBm").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Conectar") { engine.ble.connect(ring.id) }
                            .buttonStyle(.borderedProminent)
                            .tint(.teal)
                            .controlSize(.small)
                    }
                    if ring.id != engine.ble.discovered.last?.id { Divider() }
                }
            }
        }
    }

    // MARK: Sincronização

    private var syncCard: some View {
        SectionCard(title: "Sincronização") {
            StatusRow(label: "Servidor", value: engine.settings.server, tint: .secondary)
            StatusRow(label: "Chave da ponte",
                      value: engine.settings.hasBridge ? "configurada" : "não configurada",
                      tint: engine.settings.hasBridge ? .green : .orange)
            if let history = engine.historyStatus {
                StatusRow(label: "Histórico", value: history, tint: .blue)
            }
            StatusRow(label: "Upload", value: engine.uploadStatus, tint: .secondary)
            if let last = engine.lastUpload {
                StatusRow(label: "Último envio", value: last.formatted(date: .omitted, time: .standard))
            }
            StatusRow(label: "Fila local", value: "\(engine.pendingCount) amostra(s)")
        }
    }
}
