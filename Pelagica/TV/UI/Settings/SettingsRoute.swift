//
//  SettingsRoute.swift
//  Pelagica
//

import Foundation

enum SettingsRoute: Hashable {
    case attributions
    case licenses
    case license(OpenSourceLicense)
}
