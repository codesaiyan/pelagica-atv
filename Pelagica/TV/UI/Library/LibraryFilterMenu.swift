//
//  LibraryFilterMenu.swift
//  Pelagica
//

import SwiftUI

struct LibraryFilterMenu: View {
    @Binding var watchFilter: LibraryItemsModel.WatchFilter

    var body: some View {
        Menu {
            Picker(Strings.Library.filter, selection: $watchFilter) {
                Label(Strings.Live.filterAll, systemImage: "square.grid.2x2").tag(LibraryItemsModel.WatchFilter.all)
                Label(
                    Strings.Library.filterUnwatched,
                    systemImage: "circle"
                ).tag(LibraryItemsModel.WatchFilter.unwatched)
                Label(
                    Strings.Library.filterInProgress,
                    systemImage: "circle.lefthalf.filled"
                ).tag(LibraryItemsModel.WatchFilter.inProgress)
                Label(
                    Strings.Library.filterWatched,
                    systemImage: "checkmark.circle.fill"
                ).tag(LibraryItemsModel.WatchFilter.watched)
            }
        } label: {
            Label(
                Strings.Library.filter,
                systemImage: watchFilter == .all
                    ? "line.3.horizontal.decrease.circle"
                    : "line.3.horizontal.decrease.circle.fill"
            )
        }
    }
}
