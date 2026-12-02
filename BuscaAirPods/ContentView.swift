import SwiftUI

struct ContentView: View {
    @StateObject private var sound = SoundEngine()
    @StateObject private var scanner = BLEScanner()

    var body: some View {
        TabView {
            SoundView(sound: sound)
                .tabItem { Label("Sonar", systemImage: "speaker.wave.3.fill") }

            // Para quitar el radar: borra estas 2 líneas y el archivo Radar.swift.
            RadarView(scanner: scanner)
                .tabItem { Label("Radar", systemImage: "dot.radiowaves.left.and.right") }
        }
        .overlay(alignment: .topLeading) {
            HiddenVolumeView()
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)
        }
    }
}

struct SoundView: View {
    @ObservedObject var sound: SoundEngine
    @State private var confirming = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Busca tus AirPods")
                    .font(.largeTitle.bold())
                    .padding(.top, 8)

                routeCard

                Picker("Duración", selection: $sound.duration) {
                    ForEach(SoundEngine.Duration.allCases) { d in
                        Text(d.label).tag(d)
                    }
                }
                .pickerStyle(.segmented)

                Button {
                    if sound.isPlaying {
                        sound.stop()
                    } else {
                        confirming = true
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: sound.isPlaying ? "stop.fill" : "speaker.wave.3.fill")
                            .font(.system(size: 44))
                        Text(sound.isPlaying ? "PARAR" : "HACER SONAR")
                            .font(.title2.bold())
                        if sound.isPlaying {
                            Text(timeString).font(.title3.monospacedDigit())
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 150)
                }
                .buttonStyle(.borderedProminent)
                .tint(sound.isPlaying ? .red : .blue)

                if let error = sound.errorText {
                    Text(error)
                        .font(.footnote)
                        .foregroundColor(.red)
                }

                HStack {
                    Text("Elegir salida de audio a mano")
                    Spacer()
                    RoutePicker().frame(width: 44, height: 44)
                }

                Button {
                    openFindMy()
                } label: {
                    Label("Abrir la app Buscar", systemImage: "location.magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                tips
            }
            .padding()
        }
        .alert("¿Te has quitado los AirPods?", isPresented: $confirming) {
            Button("Cancelar", role: .cancel) {}
            Button("Sí, hacer sonar") { sound.start() }
        } message: {
            Text("El sonido sube hasta el volumen máximo. Con ellos puestos puede dañarte el oído.")
        }
    }

    private var routeCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Salida de audio ahora mismo")
                .font(.caption)
                .foregroundColor(.secondary)
            Label(sound.routeName, systemImage: sound.routeIsBluetooth ? "airpodspro" : "iphone")
                .font(.headline)
            if !sound.routeIsBluetooth {
                Text("⚠️ Ahora saldría por el iPhone, no por los AirPods. Sácalos del estuche, comprueba que están conectados o elígelos con el botón de abajo.")
                    .font(.footnote)
                    .foregroundColor(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .cornerRadius(14)
    }

    private var tips: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Para que funcione")
                .font(.headline)
            Text("• Sácalos del estuche: con la tapa cerrada se desconectan y no pueden sonar.")
            Text("• Ajustes → Bluetooth → (i) junto a tus AirPods → desactiva «Detección automática de oído». Si no, fuera del oído el sonido sale por el iPhone.")
            Text("• Mientras suena, la app mantiene el volumen del iPhone al máximo. Para bajarlo, pulsa PARAR.")
            Text("• Con el iPhone bloqueado sigue sonando.")
        }
        .font(.footnote)
        .foregroundColor(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var timeString: String {
        let s = Int(sound.elapsed)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func openFindMy() {
        guard let url = URL(string: "findmy://") else { return }
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok, let web = URL(string: "https://www.icloud.com/find") {
                UIApplication.shared.open(web)
            }
        }
    }
}
