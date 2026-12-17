//
//  PelagicaCardView.swift
//  Pelagica
//
//  TVUIKit card with a white focus ring around the artwork.
//

import TVUIKit
import UIKit

class PelagicaCardView: TVCardView {
    private let ringView = UIView()

    func installFocusRing(cornerRadius: CGFloat, inset: CGFloat = 5, lineWidth: CGFloat = 5) {
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.isUserInteractionEnabled = false
        ringView.backgroundColor = .clear
        ringView.layer.cornerRadius = cornerRadius + inset
        ringView.layer.cornerCurve = .continuous
        ringView.layer.borderWidth = lineWidth
        ringView.layer.borderColor = UIColor.white.cgColor
        ringView.alpha = 0
        contentView.addSubview(ringView)

        NSLayoutConstraint.activate([
            ringView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: -inset),
            ringView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: -inset),
            ringView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: inset),
            ringView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: inset),
        ])
    }

    func setFocusRing(_ focused: Bool, coordinator: UIFocusAnimationCoordinator? = nil) {
        let apply = { self.ringView.alpha = focused ? 1 : 0 }
        if let coordinator {
            coordinator.addCoordinatedAnimations(apply, completion: nil)
        } else {
            UIView.animate(withDuration: 0.15, animations: apply)
        }
    }
}
