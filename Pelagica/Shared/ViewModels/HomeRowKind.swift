//
//  HomeRowKind.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

nonisolated enum HomeRowKind {
    case poster(detailText: @Sendable (BaseItemDto) -> String)
    case continueStyle(titleLine: ContinueWatchingTitleLine?, detailLines: [ContinueWatchingDetailLine]?)
}
