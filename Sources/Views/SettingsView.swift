import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var engine: SyncEngine

    var body: some View {
        NavigationStack {
            SettingsForm(settings: engine.settings, health: engine.health)
                .navigationTitle("Ajustes")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct SettingsForm: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var health: HealthStore

    var body: some View {
        Form {
            Section {
                TextField("https://seu-app.manus.space", text: $settings.server)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Cole a chave da ponte", text: $settings.token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.footnote, design: .monospaced))
            } header: {
                Text("Ponte Vitalis")
            } footer: {
                Text("No PWA Vitalis, abra Conexões → anel Ola88 → “Gerar chave”. Copie o endereço do servidor e a chave para cá. Sem isso o app funciona, mas não envia nada para o super app.")
            }

            Section {
                Stepper("Altura: \(settings.heightCm) cm", value: $settings.heightCm, in: 120...220)
                Stepper("Peso: \(settings.weightKg) kg", value: $settings.weightKg, in: 35...200)
                Stepper("Idade: \(settings.age) anos", value: $settings.age, in: 10...100)
                Picker("Sexo", selection: $settings.male) {
                    Text("Masculino").tag(true)
                    Text("Feminino").tag(false)
                }
            } header: {
                Text("Perfil do anel")
            } footer: {
                Text("O anel usa esses dados para calibrar passos, calorias e zonas de frequência cardíaca.")
            }

            Section {
                Toggle("Medir automaticamente", isOn: $settings.autoMeasure)
                Button {
                    health.requestAuthorization()
                } label: {
                    HStack {
                        Text("Autorizar app Saúde")
                        Spacer()
                        Image(systemName: health.isAuthorized ? "checkmark.circle.fill" : "heart.circle")
                            .foregroundStyle(health.isAuthorized ? .green : .pink)
                    }
                }
                if let error = health.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Apple Saúde")
            } footer: {
                Text("FC, oxigênio, passos, distância, energia, HRV e temperatura medidos pelo anel são gravados no app Saúde. O Strava lê o Saúde (via app ou ponte) e o Vitalis também mostra tudo junto.")
            }

            Section {
                LabeledContent("Modelo", value: "Ola88 Ultra")
                LabeledContent("Serviço BLE", value: "be9400…")
                LabeledContent("Protocolo", value: "YCBT")
            } header: {
                Text("Sobre")
            } footer: {
                Text("Vitalis Bridge 1.0 — leitor do anel OLA ESPORTE para o super app Vitalis. O anel não possui NFC; cartões ficam na carteira digital do PWA.")
            }
        }
    }
}
