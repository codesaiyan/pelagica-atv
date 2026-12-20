//
//  AppIconButton.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct AppIconButton: View {
    let icon: AppIconOption
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: LayoutSpacing.medium) {
                Image(icon.assetName)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 200, height: 120)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(isSelected ? Color.white : Color.white.opacity(0.1), lineWidth: isSelected ? 3 : 1)
                    )

                Text(icon.label)
                    .font(.eyebrow)
                    .foregroundStyle(isSelected ? .white : .secondary)
            }
        }
        .buttonStyle(.card)
    }
}
