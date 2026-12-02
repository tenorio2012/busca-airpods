import AVFoundation
import Combine

/// Genera un pitido largo, agudo y pulsante (barrido de 2 a 3,6 kHz) y lo reproduce
/// en bucle por la salida de audio actual (los AirPods si están conectados).
///
/// El audio se pre-renderiza en dos buffers: una introducción de 3 s con volumen
/// creciente (para no soltar el máximo de golpe) y un bucle a volumen completo.
final class SoundEngine: ObservableObject {

    enum Duration: Int, CaseIterable, Identifiable {
        case oneMinute = 60
        case threeMinutes = 180
        case tenMinutes = 600
        case untilStopped = 0

        var id: Int { rawValue }

        var label: String {
            switch self {
            case .oneMinute: return "1 min"
            case .threeMinutes: return "3 min"
            case .tenMinutes: return "10 min"
            case .untilStopped: return "Sin límite"
            }
        }
    }

    @Published var isPlaying = false
    @Published var elapsed: TimeInterval = 0
    @Published var routeName = "—"
    @Published var routeIsBluetooth = false
    @Published var errorText: String?
    @Published var duration: Duration = .threeMinutes

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let introBuffer: AVAudioPCMBuffer
    private let loopBuffer: AVAudioPCMBuffer
    private var timer: Timer?
    private var startDate = Date()
    private var observers: [NSObjectProtocol] = []

    init() {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        introBuffer = SoundEngine.makeBuffer(format: format, periods: 5, rampFrom: 0.25)
        loopBuffer = SoundEngine.makeBuffer(format: format, periods: 5, rampFrom: 1.0)

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)

        let nc = NotificationCenter.default

        observers.append(nc.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshRoute()
        })

        observers.append(nc.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            guard let self = self, self.isPlaying else { return }
            if let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
               AVAudioSession.InterruptionType(rawValue: raw) == .began {
                self.stop()
            }
        })

        // Si cambia la salida (p. ej. se conectan los AirPods) el motor se para: lo reanudamos.
        observers.append(nc.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine, queue: .main
        ) { [weak self] _ in
            guard let self = self, self.isPlaying else { return }
            self.startPlayback()
        })

        prepareSession()
        refreshRoute()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - Control

    func start() {
        guard !isPlaying else { return }
        errorText = nil
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            errorText = "No se pudo activar el audio: \(error.localizedDescription)"
            return
        }

        VolumeHelper.shared.setMax()
        refreshRoute()

        guard startPlayback() else { return }

        startDate = Date()
        elapsed = 0
        isPlaying = true

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.elapsed = Date().timeIntervalSince(self.startDate)
            self.refreshRoute()
            VolumeHelper.shared.setMax()
            if self.duration != .untilStopped, self.elapsed >= Double(self.duration.rawValue) {
                self.stop()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isPlaying = false
        refreshRoute()
    }

    @discardableResult
    private func startPlayback() -> Bool {
        player.stop()
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                errorText = "No se pudo iniciar el sonido: \(error.localizedDescription)"
                return false
            }
        }
        player.scheduleBuffer(introBuffer, at: nil, options: [], completionHandler: nil)
        player.scheduleBuffer(loopBuffer, at: nil, options: .loops, completionHandler: nil)
        player.play()
        return true
    }

    // MARK: - Sesión y salida

    private func prepareSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        } catch {
            errorText = "No se pudo configurar el audio: \(error.localizedDescription)"
        }
    }

    func refreshRoute() {
        let bluetoothPorts: [AVAudioSession.Port] = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE]
        if let output = AVAudioSession.sharedInstance().currentRoute.outputs.first {
            routeName = output.portName
            routeIsBluetooth = bluetoothPorts.contains(output.portType)
        } else {
            routeName = "—"
            routeIsBluetooth = false
        }
    }

    // MARK: - Síntesis

    /// Patrón de 0,6 s: pitido de 0,46 s con barrido 2.0 → 3.6 kHz + silencio de 0,14 s.
    /// Se añaden armónicos y saturación suave para que suene más "penetrante" en un altavoz diminuto.
    private static func makeBuffer(format: AVAudioFormat, periods: Int, rampFrom: Double) -> AVAudioPCMBuffer {
        let sampleRate = format.sampleRate
        let periodSeconds = 0.6
        let beepSeconds = 0.46
        let edge = 0.012
        let periodFrames = Int(sampleRate * periodSeconds)
        let totalFrames = periodFrames * periods

        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(totalFrames))!
        buffer.frameLength = AVAudioFrameCount(totalFrames)
        let data = buffer.floatChannelData![0]

        let twoPi = 2.0 * Double.pi
        var phase = 0.0

        for i in 0..<totalFrames {
            let t = Double(i % periodFrames) / sampleRate
            var sample = 0.0

            if t < beepSeconds {
                let u = t / beepSeconds
                let frequency = 2000.0 + 1600.0 * u
                phase += twoPi * frequency / sampleRate
                if phase > twoPi { phase -= twoPi }

                var envelope = 1.0
                if t < edge {
                    envelope = t / edge
                } else if t > beepSeconds - edge {
                    envelope = (beepSeconds - t) / edge
                }

                let raw = sin(phase) + 0.45 * sin(3.0 * phase) + 0.2 * sin(5.0 * phase)
                sample = tanh(1.6 * raw) * 0.92 * envelope
            }

            let progress = Double(i) / Double(totalFrames)
            let gain = rampFrom + (1.0 - rampFrom) * progress
            data[i] = Float(sample * gain)
        }
        return buffer
    }
}
