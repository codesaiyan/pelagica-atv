//
//  ItemVideosSection.swift
//  Pelagica
//

import JellyfinAPI
import SwiftUI

/// A row of playable videos on a detail page: local trailers or extras.
struct ItemVideosSection: View {
    let title: String
    let videos: [BaseItemDto]
    var detailText: ((BaseItemDto) -> String)?
    var imageSource: ((BaseItemDto) -> ItemImages.Source?)?
    let onPlay: (BaseItemDto) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)
                .padding(.leading, 90)
            
            videosRow
                .focusSection()
        }
    }
    
    private var videosRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 32) {
                ForEach(videos, id: \.id) { video in
                    VideoCard(
                        video: video,
                        detailText: detailText?(video),
                        imageSource: imageSource?(video) ?? ItemImages.primary(video),
                        showsDuration: detailText == nil,
                        onPlay: onPlay
                    )
                }
            }
            .padding(.horizontal, 90)
        }
        .scrollClipDisabled()
    }
}

private struct VideoCard: View {
    @EnvironmentObject private var appState: AppState
    let video: BaseItemDto
    let detailText: String?
    let imageSource: ItemImages.Source?
    let showsDuration: Bool
    var onPlay: (BaseItemDto) -> Void
    
    private let cardWidth: CGFloat = 420
    private let cornerRadius: CGFloat = 12
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                onPlay(video)
            } label: {
                thumbnail
            }
            .buttonStyle(.card)
            
            VStack(alignment: .leading, spacing: 8) {
                Text(video.name ?? i18n.t("item:unknown_item"))
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let detailText, !detailText.isEmpty {
                    Text(detailText)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(width: cardWidth, alignment: .leading)
    }
    
    private var thumbnailHeight: CGFloat { cardWidth * 9.0 / 16.0 }
    
    private var thumbnail: some View {
        ZStack(alignment: .topTrailing) {
            Color.white.opacity(0.06)
            
            AsyncImage(url: imageURL) { phase in
                ZStack {
                    SkeletonView()
                        .opacity(phase.image == nil && !isFailure(phase) ? 1 : 0)
                    fallbackIcon
                        .opacity(isFailure(phase) ? 1 : 0)
                    if let image = phase.image {
                        Color.clear.overlay {
                            image.resizable().scaledToFill()
                        }
                        .clipped()
                    }
                }
            }
            
            if showsDuration, let durationText {
                Text(durationText)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.7), in: Capsule())
                    .padding(10)
            }
        }
        .frame(width: cardWidth, height: thumbnailHeight)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
    
    private var durationText: String? {
        guard let ticks = video.runTimeTicks else { return nil }
        let minutes = Int(Double(ticks) / 600_000_000)
        return "\(minutes)m"
    }
    
    private var fallbackIcon: some View {
        Image(systemName: "film")
            .font(.system(size: 28))
            .foregroundStyle(.white.opacity(0.3))
    }
    
    private var imageURL: URL? {
        ItemImages.url(imageSource, client: appState.client, width: 840, height: 473)
    }
    
    private func isFailure(_ phase: AsyncImagePhase) -> Bool {
        if case .failure = phase { return true }
        return false
    }
}
