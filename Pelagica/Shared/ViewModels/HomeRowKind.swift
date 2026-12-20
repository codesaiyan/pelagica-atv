//
//  HomeRowKind.swift
//  Pelagica
//

import Foundation
import Get
import IdentifiedCollections
import JellyfinAPI
import Observation

enum HomeRowKind {
    case poster(detailText: (BaseItemDto) -> String)
    case continueStyle(titleLine: ContinueWatchingTitleLine?, detailLines: [ContinueWatchingDetailLine]?)
}
