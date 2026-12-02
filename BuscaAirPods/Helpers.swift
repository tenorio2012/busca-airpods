import SwiftUI
import MediaPlayer
import AVKit

/// Sube el volumen del sistema al máximo usando el slider interno de MPVolumeView.
/// Es un truco no oficial: si deja de funcionar, no pasa nada (la app sigue sonando
/// y solo habría que subir el volumen a mano).
final class VolumeHelper {
    static let shared = VolumeHelper()

    let view: MPVolumeView = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))

    private init() {}

    func setMax() {
        DispatchQueue.main.async {
            if let slider = self.view.subviews.compactMap({ $0 as? UISlider }).first {
                slider.value = 1.0
            }
        }
    }
}

/// MPVolumeView tiene que estar dentro de la jerarquía de vistas para poder cambiar el volumen.
struct HiddenVolumeView: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        VolumeHelper.shared.view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

/// Botón nativo de AirPlay / salida de audio: permite elegir los AirPods a mano.
struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.activeTintColor = .systemBlue
        picker.tintColor = .label
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
