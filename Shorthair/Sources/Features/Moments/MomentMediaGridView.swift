import PhotosUI
import SwiftUI

/// Authentic WeChat Moments 3×3 nine-grid photo picker & uploader:
/// - Instant 1-tap PhotosPicker on the '+' tile (up to remaining slots out of 9)
/// - Native long-press drag-to-reorder with spring animation + haptics
/// - Live per-tile circular upload progress ring & 1-tap retry on failure
/// - Tap any tile to open full-screen zoomable lightbox
struct MomentMediaGridView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var attachments: [LocalPhotoAttachment]
    @Binding var pickerItems: [PhotosPickerItem]
    let maxCount: Int
    let api: BlogAPIClient
    let onTapAttachment: (Int) -> Void
    let onRemoveAttachment: (UUID) -> Void
    let onRetryAttachment: (UUID) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 3)

    private var remainingSlots: Int {
        max(0, maxCount - attachments.count)
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: columns, spacing: 7) {
                ForEach(Array(attachments.enumerated()), id: \.element.id) { index, item in
                    PhotoGridTile(
                        attachment: item,
                        index: index,
                        api: api,
                        onTap: { onTapAttachment(index) },
                        onRemove: {
                            Haptics.light()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                onRemoveAttachment(item.id)
                            }
                        },
                        onRetry: {
                            Haptics.light()
                            onRetryAttachment(item.id)
                        }
                    )
                    .draggable(item.id.uuidString) {
                        PhotoDragPreview(attachment: item, api: api)
                    }
                    .dropDestination(for: String.self) { dropped, _ in
                        guard let raw = dropped.first,
                              let sourceUUID = UUID(uuidString: raw),
                              sourceUUID != item.id,
                              let fromIdx = attachments.firstIndex(where: { $0.id == sourceUUID }),
                              let toIdx = attachments.firstIndex(where: { $0.id == item.id })
                        else {
                            return false
                        }
                        Haptics.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                            let moved = attachments.remove(at: fromIdx)
                            attachments.insert(moved, at: toIdx)
                        }
                        return true
                    } isTargeted: { targeted in
                        if targeted {
                            Haptics.soft()
                        }
                    }
                }

                // WeChat-style '+' Add Tile
                if remainingSlots > 0 {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: remainingSlots,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(p.cardSubBg)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(
                                            p.cardBorder,
                                            style: StrokeStyle(lineWidth: 1.2, dash: attachments.isEmpty ? [] : [5, 4])
                                        )
                                )
                            VStack(spacing: 5) {
                                Image(systemName: "plus")
                                    .font(.system(size: 26, weight: .light))
                                    .foregroundStyle(p.inkMuted)
                                if !attachments.isEmpty {
                                    Text("\(attachments.count)/\(maxCount)")
                                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(p.inkMuted)
                                }
                            }
                        }
                        .aspectRatio(1, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                }
            }

            if attachments.count > 1 {
                HStack(spacing: 4) {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 11))
                    Text("长按图片拖拽可调整九宫格顺序")
                        .font(.system(size: 11.5))
                }
                .foregroundStyle(p.inkMuted)
                .padding(.top, 2)
            }
        }
    }
}

private struct PhotoGridTile: View {
    let attachment: LocalPhotoAttachment
    let index: Int
    let api: BlogAPIClient
    let onTap: () -> Void
    let onRemove: () -> Void
    let onRetry: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let img = attachment.previewImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                        } else if let remotePath = attachment.uploadState.uploadedPath,
                                  let url = api.resolveURL(remotePath) {
                            CachedAsyncImage(url: url, contentMode: .fill) {
                                Color.gray.opacity(0.16)
                            }
                        } else {
                            Color.gray.opacity(0.16)
                        }
                    }
                    .clipped()
                    .overlay {
                        uploadOverlay
                    }
            }
            .buttonStyle(.plain)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            // Delete Badge
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.black.opacity(0.58)))
                    .padding(5)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var uploadOverlay: some View {
        switch attachment.uploadState {
        case .queued, .uploading:
            ZStack {
                Color.black.opacity(0.38)
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.28), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: attachment.uploadState.progress)
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.15), value: attachment.uploadState.progress)
                }
                .frame(width: 28, height: 28)
            }
        case .failed:
            ZStack {
                Color.black.opacity(0.58)
                Button(action: onRetry) {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .font(.system(size: 22))
                        Text("重试")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
        case .uploaded:
            EmptyView()
        }
    }
}

private struct PhotoDragPreview: View {
    let attachment: LocalPhotoAttachment
    let api: BlogAPIClient

    var body: some View {
        Group {
            if let img = attachment.previewImage {
                Image(uiImage: img).resizable().scaledToFill()
            } else if let path = attachment.uploadState.uploadedPath, let url = api.resolveURL(path) {
                CachedAsyncImage(url: url, contentMode: .fill) { Color.gray.opacity(0.2) }
            } else {
                Color.gray.opacity(0.2)
            }
        }
        .frame(width: 88, height: 88)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
