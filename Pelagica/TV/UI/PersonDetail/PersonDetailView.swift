//
//  PersonDetailView.swift
//  Pelagica
//

import IdentifiedCollections
import JellyfinAPI
import LazyState
import NukeUI
import SwiftUI

struct PersonDetailView: View {
    @Environment(AppState.self) private var appState

    @LazyState private var model: PersonDetailModel
    @State private var isShowingBiography = false

    @Namespace private var heroNamespace
    @FocusState private var isHeroFocused: Bool
    @State private var scrollPosition = ScrollPosition(edge: .top)

    init(route: PersonDetailRoute) {
        _model = LazyState { PersonDetailModel(route: route) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LayoutSpacing.screenEdge) {
                PersonDetailHeroSection(
                    model: model,
                    isHeroFocused: $isHeroFocused,
                    heroNamespace: heroNamespace
                )
                .focusScope(heroNamespace)
                .focusSection()

                PersonDetailFilmographySection(model: model)
            }
            .padding(.horizontal, LayoutSpacing.screenEdge)
            .padding(.vertical, LayoutSpacing.page)
        }
        .scrollPosition($scrollPosition)
        .onChange(of: isHeroFocused) { _, isFocused in
            guard isFocused else { return }
            withAnimation { scrollPosition.scrollTo(edge: .top) }
        }
        .background(PelagicaBackground())
        .task {
            model.bind(appState: appState)
            await model.load()
        }
        .sheet(isPresented: $isShowingBiography) {
            PersonDetailBiographySheet(model: model)
                .onExitCommand { isShowingBiography = false }
        }
    }

}

#Preview {
    PersonDetailView(route: PersonDetailRoute(id: "preview", name: "Preview Person"))
        .environment(AppState())
}
