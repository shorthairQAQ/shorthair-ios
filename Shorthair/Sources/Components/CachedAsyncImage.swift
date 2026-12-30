import SwiftUI
import UIKit

struct CachedAsyncImage<Placeholder: View>: View {
    let url: URL?
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var loadedImage: UIImage?
    @State private var didFail = false

    var body: some View {
        ZStack {
            if let image = loadedImage {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity.animation(.easeOut(duration: 0.22)))
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            guard let url else {
                loadedImage = nil
                didFail = true
                return
            }
            didFail = false
            if let img = await ImageCache.shared.image(for: url) {
                loadedImage = img
            } else {
                didFail = true
            }
        }
    }
}

/// Asynchronous remote video first-frame cover view backed by VideoThumbnailCache
/// (memory + on-disk JPEG cache + HTTP Range keyframe extraction via AVAssetImageGenerator).
struct VideoThumbnailView: View {
    let url: URL

    @State private var thumbnail: UIImage?
    @State private var isLoading = true

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x1A2033), Color(hex: 0x262038)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(.easeOut(duration: 0.22)))
            } else if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white.opacity(0.65))
            } else {
                Image(systemName: "film")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .task(id: url) {
            isLoading = true
            let img = await VideoThumbnailCache.shared.thumbnail(for: url)
            thumbnail = img
            isLoading = false
        }
    }
}
