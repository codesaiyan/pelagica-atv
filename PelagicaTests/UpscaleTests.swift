import AetherEngine
import CoreGraphics
import Foundation
import Testing
@testable import Pelagica

private func scratchDefaults(_ name: String) -> UserDefaults {
    let suite = "pelagica.upscale.\(name).\(UUID().uuidString)"
    return UserDefaults(suiteName: suite)!
}

@MainActor
@Suite("Upscaling and forced Dolby Vision settings")
struct UpscalePreferencesTests {
    @Test func defaultsMatchTheDeviceValues() {
        let prefs = PlaybackPreferences(defaults: scratchDefaults("defaults"))
        #expect(prefs.enhancedUpscaling)
        #expect(prefs.lineArtUpscaling)
        #expect(prefs.animationStyle == .sharp)
        #expect(prefs.fullHDUpscaling)
        #expect(prefs.deinterlaceDecomb)
        #expect(prefs.upscalingMode == .withAnimation)
        #expect(!prefs.forceDolbyVisionOnNonDVDisplay)
        #expect(!prefs.preferHDR10PlusOverForcedDolbyVision)
        #expect(prefs.dolbyVisionOnHDR10Mode == .off)
    }

    @Test func enhancedUpscalingPickerMapsOntoTheTwoSwitches() {
        let defaults = scratchDefaults("mode")
        let prefs = PlaybackPreferences(defaults: defaults)
        prefs.upscalingMode = .enabled
        #expect(prefs.enhancedUpscaling && !prefs.lineArtUpscaling)
        #expect(defaults.object(forKey: "playback.enhancedUpscaling") as? Bool == true)
        #expect(defaults.object(forKey: "playback.lineArtUpscaling") as? Bool == false)
        prefs.upscalingMode = .off
        #expect(!prefs.enhancedUpscaling && !prefs.lineArtUpscaling)
        #expect(PlaybackPreferences(defaults: defaults).upscalingMode == .off)
        #expect(EnhancedUpscalingMode(enhanced: false, lineArt: true) == .off)
        prefs.upscalingMode = .withAnimation
        #expect(prefs.enhancedUpscaling && prefs.lineArtUpscaling)
        #expect(PlaybackPreferences(defaults: defaults).upscalingMode == .withAnimation)
    }

    @Test func animationStyleDefaultsToSharpAndPersists() {
        let defaults = scratchDefaults("style")
        let prefs = PlaybackPreferences(defaults: defaults)
        #expect(prefs.animationStyle == .sharp)
        prefs.animationStyle = .natural
        #expect(defaults.string(forKey: "playback.animationStyle") == "natural")
        #expect(PlaybackPreferences(defaults: defaults).animationStyle == .natural)
        #expect(AnimationUpscalingStyle.sharp.lineArtMode == .restore)
        #expect(AnimationUpscalingStyle.soft.lineArtMode == .restoreSoft)
        #expect(AnimationUpscalingStyle.natural.lineArtMode == .upscaleOnly)
    }

    @Test func fullHDAndDecombPersist() {
        let defaults = scratchDefaults("toggles")
        let prefs = PlaybackPreferences(defaults: defaults)
        prefs.fullHDUpscaling = true
        prefs.deinterlaceDecomb = false
        #expect(defaults.object(forKey: "playback.fullHDUpscaling") as? Bool == true)
        #expect(defaults.object(forKey: "playback.deinterlaceDecomb") as? Bool == false)
        let reloaded = PlaybackPreferences(defaults: defaults)
        #expect(reloaded.fullHDUpscaling)
        #expect(!reloaded.deinterlaceDecomb)
    }

    @Test func dolbyVisionPickerMapsOntoTheTwoValues() {
        let defaults = scratchDefaults("dv")
        let prefs = PlaybackPreferences(defaults: defaults)
        prefs.dolbyVisionOnHDR10Mode = .enabled
        #expect(prefs.forceDolbyVisionOnNonDVDisplay && !prefs.preferHDR10PlusOverForcedDolbyVision)
        prefs.dolbyVisionOnHDR10Mode = .hdr10PlusFirst
        #expect(prefs.forceDolbyVisionOnNonDVDisplay && prefs.preferHDR10PlusOverForcedDolbyVision)
        #expect(PlaybackPreferences(defaults: defaults).preferHDR10PlusOverForcedDolbyVision)
        prefs.dolbyVisionOnHDR10Mode = .off
        #expect(!prefs.forceDolbyVisionOnNonDVDisplay && !prefs.preferHDR10PlusOverForcedDolbyVision)
        #expect(!PlaybackPreferences(defaults: defaults).forceDolbyVisionOnNonDVDisplay)
        #expect(DolbyVisionOnHDR10Mode(force: false, preferHDR10Plus: true) == .off)
    }
}

@Suite("Player upscale options")
struct PlayerUpscaleOptionsTests {
    @Test func requestedSettingsProduceTheExpectedLoadOptions() {
        let options = PlayerUpscaleOptions.make(
            setting: PlayerUpscaleOptions.Settings(
                enhancedUpscaling: true,
                lineArtUpscaling: false,
                animationStyle: .sharp,
                fullHDUpscaling: true,
                deinterlaceDecomb: true,
                forceDolbyVisionOnNonDVDisplay: false,
                preferHDR10PlusOverForcedDolbyVision: false
            ),
            override: nil,
            animated: false
        )
        #expect(options.upscalesLowResolutionVideo)
        #expect(options.upscaleScaler == .automatic)
        #expect(options.upscalesFullHDVideo)
        #expect(options.ewaLanczos == EWALanczosSettings())
        #expect(options.lineArt == LineArtSettings(mode: .restore, size: .small))
        #expect(options.deinterlaceDecomb)
        #expect(!options.forceDolbyVisionOnNonDVDisplay)
        #expect(!options.preferHDR10PlusOverForcedDolbyVision)
    }

    private func animationSettings(enhanced: Bool) -> PlayerUpscaleOptions.Settings {
        PlayerUpscaleOptions.Settings(
            enhancedUpscaling: enhanced,
            lineArtUpscaling: true,
            animationStyle: .soft,
            fullHDUpscaling: false,
            deinterlaceDecomb: true,
            forceDolbyVisionOnNonDVDisplay: false,
            preferHDR10PlusOverForcedDolbyVision: false
        )
    }

    @Test func lineArtScalerNeedsAnimationLineArtAndOn() {
        let animated = PlayerUpscaleOptions.make(
            setting: animationSettings(enhanced: true),
            override: nil,
            animated: true
        )
        #expect(animated.upscaleScaler == .lineArt)
        #expect(animated.lineArt == LineArtSettings(mode: .restoreSoft, size: .small))

        let notAnimated = PlayerUpscaleOptions.make(
            setting: animationSettings(enhanced: true),
            override: nil,
            animated: false
        )
        #expect(notAnimated.upscaleScaler == .automatic)

        let upscalingOff = PlayerUpscaleOptions.make(
            setting: animationSettings(enhanced: false),
            override: nil,
            animated: true
        )
        #expect(upscalingOff.upscaleScaler == .automatic)
        #expect(!upscalingOff.upscalesLowResolutionVideo)
    }

    @Test func chipRestoresEachSwitchFromItsOwnSetting() {
        #expect(PlayerUpscaleOptions.upscaleSwitch(false, override: true) == false)
        #expect(PlayerUpscaleOptions.upscaleSwitch(true, override: true) == true)
        #expect(PlayerUpscaleOptions.upscaleSwitch(true, override: nil) == true)
        #expect(PlayerUpscaleOptions.upscaleSwitch(true, override: false) == false)
    }

    @Test func overrideOffTurnsBothSwitchesOff() {
        let options = PlayerUpscaleOptions.make(
            setting: PlayerUpscaleOptions.Settings(
                enhancedUpscaling: true,
                lineArtUpscaling: true,
                animationStyle: .sharp,
                fullHDUpscaling: true,
                deinterlaceDecomb: true,
                forceDolbyVisionOnNonDVDisplay: false,
                preferHDR10PlusOverForcedDolbyVision: false
            ),
            override: false,
            animated: true
        )
        #expect(!options.upscalesLowResolutionVideo)
        #expect(!options.upscalesFullHDVideo)
        #expect(options.upscaleScaler == .automatic)
    }

    @Test func toggleStateHidesDisabledAndKeepsOnAcrossReload() {
        #expect(PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: false, stageDisabled: false, override: nil
        ) == nil)
        #expect(PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: true, stageDisabled: false, override: nil
        ) == .enabled)
        #expect(PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: false, stageDisabled: false, override: true
        ) == .enabled)
        #expect(PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: true, stageDisabled: true, override: true
        ) == nil)
        #expect(PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: true, stageDisabled: false, override: false
        ) == .disabled)
        #expect(PlayerUpscaleOptions.upscaleToggleState(
            isUpscaling: false, stageDisabled: true, override: false
        ) == .disabled)
    }

    @Test(arguments: [
        (["Science Fiction", "Animation"], true),
        (["Anime"], true),
        (["Animación", "Familia"], true),
        (["アニメ"], true),
        (["Мультфильм"], true),
        (["ANIMATION"], true),
        (["Drama", "Comedy"], false),
        ([], false),
        (["Animal Planet"], false)
    ])
    func animationIsReadFromGenres(genres: [String], expected: Bool) {
        #expect(PlayerUpscaleOptions.isAnimation(genres: genres) == expected)
    }
}

@Suite("Upscale status label")
struct UpscaleStatusLabelTests {
    private let sdSize = CGSize(width: 720, height: 480)

    @Test func namesTheStagesThatRun() {
        #expect(UpscaleStatusLabel.text(
            sourceSize: sdSize, mlScale: 2, targetSize: CGSize(width: 2880, height: 2160),
            degraded: false, disabledReason: nil
        ) == "720×480 → ML 2x → Lanczos → 2880×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: sdSize, mlScale: 2, targetSize: CGSize(width: 1440, height: 960),
            degraded: true, disabledReason: nil
        ) == "720×480 → ML 2x → 1440×960")
        #expect(UpscaleStatusLabel.text(
            sourceSize: sdSize, mlScale: 2, targetSize: CGSize(width: 1440, height: 960),
            degraded: false, disabledReason: nil
        ) == "720×480 → ML 2x → 1440×960")
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1280, height: 720), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: false, disabledReason: nil
        ) == "1280×720 → Lanczos → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1280, height: 720), mlScale: nil,
            targetSize: CGSize(width: 1280, height: 720),
            degraded: true, disabledReason: nil
        ) == "1280×720 → 1280×720")
        #expect(UpscaleStatusLabel.text(
            sourceSize: sdSize, mlScale: 2, targetSize: CGSize(width: 2880, height: 2160),
            degraded: false, disabledReason: "frame budget overrun"
        ) == "off (frame budget overrun)")
    }

    @Test func fractionalMLScaleUsesShortNumber() {
        #expect(UpscaleStatusLabel.text(
            sourceSize: sdSize, mlScale: 1.5, targetSize: CGSize(width: 1080, height: 720),
            degraded: false, disabledReason: nil
        ) == "720×480 → ML 1.5x → 1080×720")
    }

    @Test func lanczosLabelIsOnePassToTheTarget() {
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1920, height: 1080), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: false, disabledReason: nil, lanczos: true
        ) == "1920×1080 → Lanczos → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1280, height: 720), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: false, disabledReason: nil, lanczos: true, ewa: true
        ) == "1280×720 → EWA Lanczos → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1920, height: 1080), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: true, disabledReason: nil, lanczos: true
        ) == "1920×1080 → Lanczos (fallback) → 3840×2160")
    }

    @Test func lineArtLabelNamesTheResampleOnlyWhenTwoTimesMisses() {
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1920, height: 1080), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: false, disabledReason: nil, lineArt: true
        ) == "1920×1080 → Restore → Line Art 2x → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1920, height: 1080), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: true, disabledReason: nil, lineArt: true
        ) == "1920×1080 → Line Art 2x → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: CGSize(width: 1280, height: 720), mlScale: nil,
            targetSize: CGSize(width: 3840, height: 2160),
            degraded: false, disabledReason: nil, lineArt: true
        ) == "1280×720 → Restore → Line Art 2x → Bilinear → 3840×2160")
    }

    @Test func lineArtLabelNamesTheRung() {
        let fullHD = CGSize(width: 1920, height: 1080)
        let uhd = CGSize(width: 3840, height: 2160)
        #expect(UpscaleStatusLabel.text(
            sourceSize: fullHD, mlScale: nil, targetSize: uhd,
            degraded: false, disabledReason: nil, lineArt: true,
            lineArtRung: LineArtSettings()
        ) == "1920×1080 → Restore S → Line Art 2x S → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: fullHD, mlScale: nil, targetSize: uhd,
            degraded: false, disabledReason: nil, lineArt: true,
            lineArtRung: LineArtSettings(mode: .restoreSoft, size: .medium)
        ) == "1920×1080 → Restore Soft M → Line Art 2x M → 3840×2160")
        #expect(UpscaleStatusLabel.text(
            sourceSize: fullHD, mlScale: nil, targetSize: uhd,
            degraded: true, disabledReason: nil, lineArt: true,
            lineArtRung: LineArtSettings(mode: .upscaleOnly)
        ) == "1920×1080 → Line Art 2x S → 3840×2160")
    }
}

@MainActor
@Suite("Upscaling chip face")
struct UpscaleChipFaceTests {
    @Test func onAndOffUseFilledAndOutlineGlyphs() {
        #expect(PlayerChipFace.upscaling(.enabled).label == "Upscaling: On")
        #expect(PlayerChipFace.upscaling(.enabled).icon == "wand.and.sparkles.inverse")
        #expect(PlayerChipFace.upscaling(.enabled).isNoted)
        #expect(PlayerChipFace.upscaling(.disabled).label == "Upscaling: Off")
        #expect(PlayerChipFace.upscaling(.disabled).icon == "wand.and.sparkles")
        #expect(!PlayerChipFace.upscaling(.disabled).isNoted)
    }
}
