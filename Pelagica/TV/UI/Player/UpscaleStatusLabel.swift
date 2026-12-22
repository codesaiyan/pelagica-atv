//
//  UpscaleStatusLabel.swift
//  Pelagica
//

import AetherEngine
import CoreGraphics
import Foundation

/// The stage chain shown in the playback info panel, source to delivered size.
/// SD runs the VideoToolbox ML pass, then Lanczos the rest of the way unless the ML output
/// already is the target. The line-art scaler restores, then upscales 2x, then resamples
/// bilinearly where 2x misses. Lanczos is one pass to the target.
nonisolated enum UpscaleStatusLabel {
    static func text(for status: UpscaleStatus) -> String {
        text(
            sourceSize: status.sourceSize,
            mlScale: status.mlScale,
            targetSize: status.targetSize,
            degraded: status.degraded,
            disabledReason: status.disabledReason,
            lineArt: status.scaler == .lineArt,
            lanczos: status.scaler == .lanczos,
            ewa: status.ewaLanczos != nil,
            lineArtRung: status.lineArt
        )
    }

    static func text(
        sourceSize: CGSize,
        mlScale: Float?,
        targetSize: CGSize,
        degraded: Bool,
        disabledReason: String?,
        lineArt: Bool = false,
        lanczos: Bool = false,
        ewa: Bool = false,
        lineArtRung: LineArtSettings? = nil
    ) -> String {
        if let disabledReason { return "off (\(disabledReason))" }
        if lanczos {
            return lanczosText(sourceSize: sourceSize, targetSize: targetSize, ewa: ewa, degraded: degraded)
        }
        if lineArt {
            return lineArtText(
                sourceSize: sourceSize,
                targetSize: targetSize,
                degraded: degraded,
                rung: lineArtRung
            )
        }
        return mlText(sourceSize: sourceSize, mlScale: mlScale, targetSize: targetSize)
    }

    private static func sizeText(_ value: CGSize) -> String {
        "\(Int(value.width.rounded()))×\(Int(value.height.rounded()))"
    }

    private static func lanczosText(
        sourceSize: CGSize,
        targetSize: CGSize,
        ewa: Bool,
        degraded: Bool
    ) -> String {
        // degraded on a Lanczos plan means a heavier stage gave way to it: EWA, line art or the ML pass.
        let scaler = ewa ? "EWA Lanczos" : degraded ? "Lanczos (fallback)" : "Lanczos"
        return [sizeText(sourceSize), scaler, sizeText(targetSize)].joined(separator: " → ")
    }

    private static func lineArtText(
        sourceSize: CGSize,
        targetSize: CGSize,
        degraded: Bool,
        rung: LineArtSettings?
    ) -> String {
        var steps = [sizeText(sourceSize)]
        if let rung {
            let rungSize = switch rung.size {
            case .small: "S"
            case .medium: "M"
            case .large: "L"
            }
            switch rung.mode {
            case .restore: steps.append("Restore \(rungSize)")
            case .restoreSoft: steps.append("Restore Soft \(rungSize)")
            case .denoise, .upscaleOnly: break
            }
            steps.append(rung.mode == .denoise ? "Line Art 2x Denoise \(rungSize)" : "Line Art 2x \(rungSize)")
        } else {
            if !degraded { steps.append("Restore") }
            steps.append("Line Art 2x")
        }
        let landsOnTarget = abs(sourceSize.width * 2 - targetSize.width) <= 1
            && abs(sourceSize.height * 2 - targetSize.height) <= 1
        if !landsOnTarget { steps.append("Bilinear") }
        steps.append(sizeText(targetSize))
        return steps.joined(separator: " → ")
    }

    private static func mlText(sourceSize: CGSize, mlScale: Float?, targetSize: CGSize) -> String {
        var steps = [sizeText(sourceSize)]
        var reached = sourceSize
        if let mlScale {
            let scale = Double(mlScale).formatted(.number.precision(.fractionLength(0...2)))
            steps.append("ML \(scale)x")
            reached = CGSize(width: sourceSize.width * CGFloat(mlScale), height: sourceSize.height * CGFloat(mlScale))
        }
        let landsOnTarget = abs(reached.width - targetSize.width) <= 1
            && abs(reached.height - targetSize.height) <= 1
        if !landsOnTarget { steps.append("Lanczos") }
        steps.append(sizeText(targetSize))
        return steps.joined(separator: " → ")
    }
}
