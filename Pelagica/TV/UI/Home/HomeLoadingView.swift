//
//  HomeLoadingView.swift
//  Pelagica
//

import SwiftUI

/// Full-screen backdrop placeholder while Home waits for its first rows.
struct HomeLoadingView: View {
    var body: some View {
        SkeletonView()
            .ignoresSafeArea()
            .accessibilityLabel(Text(Strings.Common.loading))
    }
}
