//
//  ContinueWatchingCard.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

struct ContinueWatchingCard: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigation: TabNavigationCoordinator
    @Environment(\.displayScale) private var displayScale
    let item: BaseItemDto
    let titleText: String
    let detailText: String

    private let cornerRadius: CGFloat = 12
    private let aspectRatio: CGFloat = 16.0 / 9.0

    @State private var measuredWidth: CGFloat?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FocusableCard(action: { navigation.openItem(item) }) { isFocused in
                GeometryReader { proxy in
                    thumbBody(size: proxy.size)
                        .onAppear { updateMeasuredWidth(proxy.size.width) }
                        .onChange(of: proxy.size.width) { _, newValue in
                            updateMeasuredWidth(newValue)
                        }
                }
                .aspectRatio(aspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
                .overlay { MediaFocusRing(cornerRadius: cornerRadius, isFocused: isFocused) }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(titleText)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if !detailText.isEmpty {
                    Text(detailText)
                        .font(.system(size: 18))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    @ViewBuilder
    private func thumbBody(size: CGSize) -> some View {
        ZStack(alignment: .bottom) {
            Color.white.opacity(0.06)

            CachedAsyncImage(url: imageURL) { phase in
                if let image = phase.image {
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .clipped()
                } else {
                    SkeletonView()
                }
            }
            .animation(nil, value: measuredWidth)

            if let progress {
                GeometryReader { barProxy in
                    ZStack(alignment: .leading) {
                        Color.black.opacity(0.4)
                        Color.white.frame(width: barProxy.size.width * progress)
                    }
                }
                .frame(height: 6)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private var progress: CGFloat? {
        guard
            let runtime = item.runTimeTicks, runtime > 0,
            let position = item.userData?.playbackPositionTicks
        else { return nil }
        return min(max(CGFloat(position) / CGFloat(runtime), 0), 1)
    }

    private func updateMeasuredWidth(_ width: CGFloat) {
        guard width > 0 else { return }
        if let measuredWidth, abs(measuredWidth - width) < 1 { return }
        measuredWidth = width
    }

    private var imageURL: URL? {
        guard let client = appState.client, let measuredWidth else { return nil }

        let pixelWidth = Int((measuredWidth * displayScale).rounded())
        let pixelHeight = Int((measuredWidth * displayScale / aspectRatio).rounded())

        // Backdrop only, the item's or its show's. No still, no thumb, no poster.
        let source = ItemImages.backdropLandscape(item)
        return ItemImages.url(source, client: client, width: pixelWidth, height: pixelHeight)
    }
}

