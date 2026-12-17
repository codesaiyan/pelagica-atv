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

    func installFocusRing(cornerRadius: CGFloat, lineWidth: CGFloat = 5) {
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.isUserInteractionEnabled = false
        ringView.backgroundColor = .clear
        ringView.layer.cornerRadius = cornerRadius
        ringView.layer.cornerCurve = .continuous
        ringView.layer.borderWidth = lineWidth
        ringView.layer.borderColor = UIColor(red: 0x7C / 255, green: 0xE3 / 255, blue: 0xCC / 255, alpha: 1).cgColor
        ringView.layer.zPosition = 1
        ringView.alpha = 0
        contentView.addSubview(ringView)

        NSLayoutConstraint.activate([
            ringView.topAnchor.constraint(equalTo: contentView.topAnchor),
            ringView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            ringView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            ringView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    override func didUpdateFocus(
        in context: UIFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView.map { $0 === self || $0.isDescendant(of: self) } ?? false
        setFocusRing(focused, coordinator: coordinator)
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
