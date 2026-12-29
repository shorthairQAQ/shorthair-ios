import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum CameraCaptureResult {
    case photo(UIImage)
    case video(URL)
}

/// Native iPhone Camera bridge supporting both photo capture and short video capture.
struct CameraPicker: UIViewControllerRepresentable {
    var allowVideo: Bool = true
    let onCapture: (CameraCaptureResult) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = allowVideo
            ? [UTType.image.identifier, UTType.movie.identifier]
            : [UTType.image.identifier]
        picker.videoQuality = .typeMedium
        picker.videoMaximumDuration = 120
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onCapture(.photo(image))
            } else if let mediaURL = info[.mediaURL] as? URL {
                // Copy into a safe temp URL that survives picker dismissal
                let ext = mediaURL.pathExtension.isEmpty ? "mov" : mediaURL.pathExtension
                let dest = FileManager.default.temporaryDirectory
                    .appendingPathComponent("cam-\(UUID().uuidString).\(ext)")
                try? FileManager.default.copyItem(at: mediaURL, to: dest)
                parent.onCapture(.video(dest))
            }
            parent.dismiss()
        }
    }
}
