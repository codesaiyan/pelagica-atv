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
    var itemFocus: FocusState<String?>.Binding?
    var itemFocusID: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let sharedFocus, let sharedFocusID {
            content.focused(sharedFocus, equals: sharedFocusID)
        } else if let itemFocus, let itemFocusID {
            content.focused(itemFocus, equals: itemFocusID)
        } else {
            content.focused(localFocus)
        }
    }
}
