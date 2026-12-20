//
//  HomeCardFocusModifier.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import NukeUI
import SwiftUI

struct HomeCardFocusModifier: ViewModifier {
    let sharedFocus: FocusState<HomeCardFocus?>.Binding?
    let sharedFocusID: HomeCardFocus?
    let localFocus: FocusState<Bool>.Binding

    @ViewBuilder
    func body(content: Content) -> some View {
        if let sharedFocus, let sharedFocusID {
            content.focused(sharedFocus, equals: sharedFocusID)
        } else {
            content.focused(localFocus)
        }
    }
}
