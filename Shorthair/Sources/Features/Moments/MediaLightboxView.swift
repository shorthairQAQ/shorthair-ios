import SwiftUI
import UIKit

enum LightboxItem: Identifiable, Hashable {
    case remote(URL)
    case local(id: UUID, image: UIImage)

    var id: String {
        switch self {
        case let .remote(url): return url.absoluteString
        case let .local(id, _): return id.uuidString
        }
    }

    static func == (lhs: LightboxItem, rhs: LightboxItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

struct LightboxPresentation: Identifiable {
    let id = UUID()
    let items: [LightboxItem]
    let initialIndex: Int
    var onDeleteAtIndex: ((Int) -> Void)? = nil
}

/// Full-screen WeChat-style photo viewer with swipe pagination, pinch/double-tap zoom,
/// save-to-Photos, and optional delete (when previewing inside the composer).
struct MediaLightboxView: View {
    let presentation: LightboxPresentation
    @Environment(\.dismiss) private var dismiss

    @State private var currentIndex: Int
    @State private var saveToast: String?
    @State private var dragDismissOffset: CGFloat = 0

    init(presentation: LightboxPresentation) {
        self.presentation = presentation
        self._currentIndex = State(initialValue: min(max(0, presentation.initialIndex), max(0, presentation.items.count - 1)))
    }

    var body: some View {
        ZStack {
            Color.black
                .opacity(max(0.25, 1.0 - Double(abs(dragDismissOffset)) / 360.0))
                .ignoresSafeArea()

            TabView(selection: $currentIndex) {
                ForEach(Array(presentation.items.enumerated()), id: \.element.id) { idx, item in
                    ZoomableLightboxPage(item: item)
                        .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .offset(y: dragDismissOffset)
            .simultaneousGesture(
                DragGesture(minimumDistance: 24)
                    .onChanged { val in
                        if abs(val.translation.height) > abs(val.translation.width) * 1.4, val.translation.height > 0 {
                            dragDismissOffset = val.translation.height
                        }
                    }
                    .onEnded { val in
                        if dragDismissOffset > 120 {
                            dismiss()
                        } else {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                dragDismissOffset = 0
                            }
                        }
                    }
            )

            // Top Chrome
            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Color.white.opacity(0.16)))
                    }

                    Spacer()

                    if presentation.items.count > 1 {
                        Text("\(currentIndex + 1) / \(presentation.items.count)")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Color.white.opacity(0.16)))
                    }

                    Spacer()

                    if let onDelete = presentation.onDeleteAtIndex {
                        Button(role: .destructive) {
                            Haptics.medium()
                            onDelete(currentIndex)
                            dismiss()
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color(hex: 0xFB7185))
                                .frame(width: 38, height: 38)
                                .background(Circle().fill(Color.white.opacity(0.16)))
                        }
                    } else {
                        Button {
                            saveCurrentPhoto()
                        } label: {
                            Image(systemName: "arrow.down.to.line")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Circle().fill(Color.white.opacity(0.16)))
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                Spacer()

                if let saveToast {
                    Text(saveToast)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.white.opacity(0.22)))
                        .padding(.bottom, 30)
                        .transition(.opacity)
                }
            }
        }
        .statusBarHidden(true)
    }

    private func saveCurrentPhoto() {
        guard currentIndex >= 0, currentIndex < presentation.items.count else { return }
        let item = presentation.items[currentIndex]
        Task {
            let uiImage: UIImage?
            switch item {
            case let .local(_, img):
                uiImage = img
            case let .remote(url):
                uiImage = await ImageCache.shared.image(for: url)
            }
            guard let img = uiImage else {
                showToast("原图还未加载完成")
                return
            }
            UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
            Haptics.success()
            showToast("已保存到系统相册")
        }
    }

    private func showToast(_ text: String) {
        withAnimation { saveToast = text }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation { saveToast = nil }
        }
    }
}

private struct ZoomableLightboxPage: View {
    let item: LightboxItem
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            Group {
                switch item {
                case let .local(_, img):
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                case let .remote(url):
                    CachedAsyncImage(url: url, contentMode: .fit) {
                        ProgressView()
                            .tint(.white)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(scale)
            .offset(offset)
            .gesture(
                MagnifyGesture()
                    .onChanged { value in
                        let next = lastScale * value.magnification
                        scale = min(max(next, 1.0), 4.0)
                    }
                    .onEnded { _ in
                        if scale <= 1.02 {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                scale = 1.0
                                lastScale = 1.0
                                offset = .zero
                                lastOffset = .zero
                            }
                        } else {
                            lastScale = scale
                        }
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        guard scale > 1.05 else { return }
                        offset = CGSize(
                            width: lastOffset.width + value.translation.width,
                            height: lastOffset.height + value.translation.height
                        )
                    }
                    .onEnded { _ in
                        guard scale > 1.05 else { return }
                        lastOffset = offset
                    }
            )
            .onTapGesture(count: 2) {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                    if scale > 1.1 {
                        scale = 1.0
                        lastScale = 1.0
                        offset = .zero
                        lastOffset = .zero
                    } else {
                        scale = 2.4
                        lastScale = 2.4
                    }
                }
            }
        }
    }
}
