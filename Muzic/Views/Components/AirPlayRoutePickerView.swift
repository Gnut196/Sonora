import SwiftUI
import AVKit

struct AirPlayRoutePickerView: UIViewRepresentable {
    var tintColor: UIColor = UIColor(hex: MuzicTheme.warmCreamHex)
    var activeTintColor: UIColor = UIColor(hex: MuzicTheme.warmGoldHex)

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = false
        picker.tintColor = tintColor
        picker.activeTintColor = activeTintColor
        picker.backgroundColor = .clear
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tintColor
        uiView.activeTintColor = activeTintColor
    }
}
