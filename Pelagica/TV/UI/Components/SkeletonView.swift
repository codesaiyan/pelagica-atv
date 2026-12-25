//
//  SkeletonView.swift
//  Pelagica
//

import SwiftUI

/// Shimmer sweep for skeleton placeholders. Apply it to one element per
/// placeholder so the view does not run several out-of-phase animations.
private struct ShimmerModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var size: CGSize = .zero
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .overlay {
                Color.clear
                    .overlay(alignment: .leading) {
                        if !reduceMotion, size.width > 0 {
                            let band = size.width * 0.45
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: 0),
                                    .init(color: PelagicaTheme.skeletonShimmer.opacity(0.34), location: 0.5),
                                    .init(color: .clear, location: 1)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(width: band, height: size.height)
                            .offset(x: -band + phase * (size.width + band))
                        }
                    }
                    .clipped()
                    .allowsHitTesting(false)
            }
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
            .onDisappear {
                phase = 0
            }
    }
}

extension View {
    func shimmering() -> some View {
        modifier(ShimmerModifier())
    }
}

struct SkeletonView: View {
    var body: some View {
        Rectangle()
            .fill(.surfaceSubtle)
            .shimmering()
    }
}
