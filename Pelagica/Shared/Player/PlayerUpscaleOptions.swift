//
//  PlayerUpscaleOptions.swift
//  Pelagica
//

import AetherEngine
import Foundation

/// The upscale, deinterlace and forced Dolby Vision values passed to `LoadOptions`.
nonisolated struct PlayerUpscaleOptions: Equatable, Sendable {
    /// A per-video upscale override: on or off for this video only.
    enum ToggleState: Equatable, Sendable {
        case enabled
        case disabled
    }

    /// The stored settings plus deinterlace, before the per-video override is applied.
    struct Settings: Equatable, Sendable {
        let enhancedUpscaling: Bool
        let lineArtUpscaling: Bool
        let animationStyle: AnimationUpscalingStyle
        let fullHDUpscaling: Bool
        let deinterlaceDecomb: Bool
        let forceDolbyVisionOnNonDVDisplay: Bool
        let preferHDR10PlusOverForcedDolbyVision: Bool
    }

    let upscalesLowResolutionVideo: Bool
    let upscaleScaler: UpscaleScaler
    let upscalesFullHDVideo: Bool
    let ewaLanczos: EWALanczosSettings?
    let lineArt: LineArtSettings
    let deinterlaceDecomb: Bool
    let forceDolbyVisionOnNonDVDisplay: Bool
    let preferHDR10PlusOverForcedDolbyVision: Bool

    /// EWA Lanczos for every Lanczos plan. The engine runs it only where the ratio repeats and
    /// falls back to separable Lanczos-3 elsewhere. The same value on every load keeps the chip's
    /// reload allowed.
    static let ewaLanczos = EWALanczosSettings()

    /// tvOS always uses the small line-art network; the engine steps down further where needed.
    static let lineArtSize: LineArtSettings.Size = .small

    /// The player chip can only turn upscaling off for this video. Turning it back on restores
    /// each switch from its own setting, so a 1080p-only chip does not start SD upscaling.
    static func upscaleSwitch(_ setting: Bool, override: Bool?) -> Bool {
        override == false ? false : setting
    }

    /// A stage that switched itself off is latched for the session by the engine, so it offers
    /// nothing to undo. `override == true` keeps the chip up across the rebuild, before the first
    /// upscaled frame publishes a status again. A degraded stage still reads On.
    static func upscaleToggleState(
        isUpscaling: Bool,
        stageDisabled: Bool,
        override: Bool?
    ) -> ToggleState? {
        if override == false { return .disabled }
        if stageDisabled { return nil }
        if isUpscaling || override == true { return .enabled }
        return nil
    }

    /// Server metadata names genres in the library's language, so the common translations of
    /// Animation and Anime count. Compared case and diacritic insensitively.
    static func isAnimation(genres: [String]) -> Bool {
        genres.contains { genre in
            let folded = genre.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            return animationGenreNames.contains(folded)
        }
    }

    static let animationGenreNames: Set<String> = [
        "animation", "anime", "animacion", "animacao", "animazione", "animatie", "animacja", "animace",
        "animacia", "animacio", "animasjon", "animering", "animaatio", "animasyon", "animasi", "animaatiot",
        "анимация", "мультфильм", "анімація", "аниме", "κινουμενα σχεδια", "アニメ", "アニメーション", "动画", "動畫",
        "动漫", "애니메이션", "애니", "אנימציה", "رسوم متحركة", "انیمیشن", "แอนิเมชัน", "hoạt hình"
    ]

    static func make(
        setting: Settings,
        override: Bool?,
        animated: Bool
    ) -> PlayerUpscaleOptions {
        let lowResolution = upscaleSwitch(setting.enhancedUpscaling, override: override)
        let fullHDUpscaling = upscaleSwitch(setting.fullHDUpscaling, override: override)
        let scaler: UpscaleScaler =
            lowResolution && setting.lineArtUpscaling && animated ? .lineArt : .automatic
        return PlayerUpscaleOptions(
            upscalesLowResolutionVideo: lowResolution,
            upscaleScaler: scaler,
            upscalesFullHDVideo: fullHDUpscaling,
            ewaLanczos: PlayerUpscaleOptions.ewaLanczos,
            lineArt: LineArtSettings(mode: setting.animationStyle.lineArtMode, size: lineArtSize),
            deinterlaceDecomb: setting.deinterlaceDecomb,
            forceDolbyVisionOnNonDVDisplay: setting.forceDolbyVisionOnNonDVDisplay,
            preferHDR10PlusOverForcedDolbyVision: setting.preferHDR10PlusOverForcedDolbyVision
        )
    }
}
