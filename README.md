# Vitalis Bridge — app iOS do anel Ola88 Ultra

App nativo (SwiftUI) que conecta ao anel **OLA ESPORTE Ola88 Ultra** por Bluetooth,
lê frequência cardíaca, oxigênio, passos, distância, calorias, HRV e temperatura,
grava tudo no **Apple Saúde** e envia para a **ponte do PWA Vitalis** (`/api/ingest`).

## O que ele faz

- Conexão BLE com o anel (serviço `be940000-…`, comandos `be940001`, stream `be940003`).
- Handshake completo do protocolo YCBT: relógio, perfil, unidades, monitores e status ao vivo.
- Histórico do dia (atividade, FC, SpO₂) baixado ao conectar, com ACK e checagem de CRC.
- Medições ao vivo: FC a cada 2 min, SpO₂ a cada 15 min (configurável).
- Gravação no **Apple Saúde**: FC, SpO₂, passos, distância, energia ativa, HRV, temperatura.
- Upload em fila para o Vitalis (`POST /api/ingest` com token Bearer), a cada 10 s.
- Reconexão automática e restauração de sessão BLE em segundo plano (`bluetooth-central`).

## Como gerar o .ipa sem ter um Mac

O jeito mais simples é usar o **GitHub Actions** (macOS na nuvem, gratuito para repositórios públicos):

1. Crie um repositório no GitHub e envie esta pasta `bridge/` junto com `.github/workflows/bridge-ios.yml`.
2. Abra a aba **Actions** → workflow **bridge-ios** → **Run workflow**.
3. Em ~10 minutos baixe o artefato **VitalisBridge.ipa**.
4. Instale no iPhone com **Sideloadly** (Windows/Mac) ou **AltStore/SideStore** usando seu Apple ID.
5. No iPhone: **Ajustes → Geral → VPN e Gerenciamento de Dispositivo** → confie no seu Apple ID.
6. Abra o app, autorize Bluetooth e Saúde, cole servidor + chave da ponte (tela Conexões do Vitalis).

### Conta Apple gratuita x paga

| | Gratuita | Apple Developer (US$ 99/ano) |
|---|---|---|
| HealthKit | ✅ funciona | ✅ |
| Validade da instalação | **7 dias** (re-sideload semanal) | 1 ano |
| Quantos apps | 3 | ilimitado |

> O HealthKit é permitido na conta gratuita (está entre as 9 capabilities liberadas para sideload).
> Se o Xcode reclamar do entitlement, gere o .ipa **sem** `CODE_SIGN_ENTITLEMENTS` e ative o
> HealthKit no Sideloadly em *Advanced Options → Enable HealthKit*; o Sideloadly assina com o
> perfil gratuito já com HealthKit.

## Compilar com um Mac (opcional)

```bash
brew install xcodegen
cd bridge
xcodegen generate
open VitalisBridge.xcodeproj   # selecione seu time e rode no iPhone
```

## Estrutura

```
Sources/
  App/         VitalisBridgeApp, SyncEngine, Settings
  BLE/         BLEManager (CoreBluetooth)
  Protocol/    Frame, CRC16, Commands, Events, HistorySync
  Health/      HealthStore (HealthKit)
  Net/         Uploader (POST /api/ingest)
  Views/       RingView, SettingsView, LogView
```

## Limitações conhecidas

- O protocolo YCBT foi implementado a partir da engenharia reversa pública (projeto PulseLoop);
  pequenas diferenças de firmware podem exigir ajuste nos decoders (`Events.swift`).
- Sem NFC: o anel Ola88 Ultra não tem antena NFC (confirmado no manual).
- Medições automáticas rodam enquanto o app está ativo ou acordado pelo Bluetooth; o histórico
  do dia cobre o período em que o anel ficou no pulso.
