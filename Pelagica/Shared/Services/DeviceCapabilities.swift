//
//  DeviceCapabilities.swift
//  Pelagica
//
//  Hardware facts used to pick lighter effects and playback profiles.
//

import Darwin
import Foundation

enum DeviceCapabilities {
    enum Model {
        case appleTVHD
        case appleTV4KFirstGeneration
        case modern

        init(identifier: String) {
            switch identifier {
            case "AppleTV5,3":
                self = .appleTVHD
            case "AppleTV6,2":
                self = .appleTV4KFirstGeneration
            default:
                self = .modern
            }
        }
    }

    static let modelIdentifier: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !simulated.isEmpty {
            return simulated
        }
        var info = utsname()
        uname(&info)
        let mirror = Mirror(reflecting: info.machine)
        return mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
    }()

    static let model = Model(identifier: modelIdentifier)

    /// Apple TV HD and Apple TV 4K (1st generation) use solid fills and smaller shadows.
    static let usesSolidEffects = model == .appleTVHD || model == .appleTV4KFirstGeneration
}
