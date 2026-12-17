//
//  TVPeopleShelf.swift
//  Pelagica
//
//  Cast and crew row drawn by a horizontal UIKit collection view with circular
//  TVUIKit cards.
//

import JellyfinAPI
import Nuke
import SwiftUI
import TVUIKit
import UIKit

enum TVPeopleShelfMetrics {
    static let cardWidth: CGFloat = 150
    static let cardHeight: CGFloat = 150
    static let spacing: CGFloat = 32
    static let height: CGFloat = {
        let titleHeight = UIFont.systemFont(ofSize: 24, weight: .semibold).lineHeight
        let subtitleHeight = UIFont.systemFont(ofSize: 20).lineHeight
        return cardHeight + 20 + titleHeight + 4 + subtitleHeight
    }()
}

struct TVPeopleShelf: UIViewControllerRepresentable {
    let people: [BaseItemPerson]
    let horizontalInset: CGFloat
    let client: JellyfinClient?
    let onSelect: (BaseItemPerson) -> Void

    func makeUIViewController(context: Context) -> TVPeopleShelfViewController {
        let controller = TVPeopleShelfViewController()
        controller.update(
            people: people,
            horizontalInset: horizontalInset,
            client: client,
            onSelect: onSelect
        )
        return controller
    }

    func updateUIViewController(_ controller: TVPeopleShelfViewController, context: Context) {
        controller.update(
            people: people,
            horizontalInset: horizontalInset,
            client: client,
            onSelect: onSelect
        )
    }
}

final class TVPeopleShelfViewController: UIViewController, UICollectionViewDelegate {
    nonisolated private enum Section: Hashable {
        case main
    }

    nonisolated private enum ItemID: Hashable {
        case person(String)
    }

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, ItemID>!
    private var peopleByID: [ItemID: BaseItemPerson] = [:]
    private var currentIDs: [ItemID] = []
    private var lastInset: CGFloat = -1
    private var lastSelection: (id: ItemID, time: Date)?
    private var horizontalInset: CGFloat = 0
    private var client: JellyfinClient?
    private var onSelect: (BaseItemPerson) -> Void = { _ in }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.clipsToBounds = false
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(TVPersonCell.self, forCellWithReuseIdentifier: TVPersonCell.reuseIdentifier)

        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        self.collectionView = collectionView

        dataSource = UICollectionViewDiffableDataSource<Section, ItemID>(collectionView: collectionView) { [weak self] collectionView, indexPath, identifier in
            guard let self, let person = self.peopleByID[identifier] else { return nil }
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: TVPersonCell.reuseIdentifier,
                for: indexPath
            ) as! TVPersonCell
            cell.configure(
                person: person,
                client: self.client,
                onSelect: { [weak self] in self?.select(identifier) }
            )
            return cell
        }
        applySnapshot()
    }

    func update(
        people: [BaseItemPerson],
        horizontalInset: CGFloat,
        client: JellyfinClient?,
        onSelect: @escaping (BaseItemPerson) -> Void
    ) {
        let layoutChanged = abs(lastInset - horizontalInset) > 0.5
        lastInset = horizontalInset
        self.horizontalInset = horizontalInset
        self.client = client
        self.onSelect = onSelect

        var seen = Set<ItemID>()
        var ids: [ItemID] = []
        var lookup: [ItemID: BaseItemPerson] = [:]
        for (index, person) in people.enumerated() {
            let base = person.id ?? "person-\(index)-\(person.name ?? "")"
            var id = ItemID.person(base)
            if seen.contains(id) {
                id = .person("\(base)-\(index)")
            }
            seen.insert(id)
            ids.append(id)
            lookup[id] = person
        }
        let changed = ids != currentIDs
        currentIDs = ids
        peopleByID = lookup

        guard isViewLoaded else { return }
        if layoutChanged {
            collectionView.collectionViewLayout.invalidateLayout()
        }
        if changed {
            applySnapshot()
        }
    }

    private func applySnapshot() {
        guard dataSource != nil else { return }
        var snapshot = NSDiffableDataSourceSnapshot<Section, ItemID>()
        snapshot.appendSections([.main])
        snapshot.appendItems(currentIDs, toSection: .main)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] _, _ in
            guard let self else { return nil }
            let size = NSCollectionLayoutSize(
                widthDimension: .absolute(TVPeopleShelfMetrics.cardWidth),
                heightDimension: .absolute(TVPeopleShelfMetrics.height)
            )
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = TVPeopleShelfMetrics.spacing
            section.contentInsetsReference = .none
            section.contentInsets = NSDirectionalEdgeInsets(
                top: 0,
                leading: self.horizontalInset,
                bottom: 0,
                trailing: self.horizontalInset
            )
            return section
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let id = dataSource.itemIdentifier(for: indexPath) else { return }
        collectionView.deselectItem(at: indexPath, animated: false)
        select(id)
    }

    private func select(_ id: ItemID) {
        let now = Date()
        if let lastSelection, lastSelection.id == id, now.timeIntervalSince(lastSelection.time) < 0.5 {
            return
        }
        lastSelection = (id, now)
        guard let person = peopleByID[id] else { return }
        onSelect(person)
    }
}

final class TVPersonCell: UICollectionViewCell {
    static let reuseIdentifier = "TVPersonCell"

    private let cardView = PelagicaCardView()
    private let imageView = UIImageView()
    private let fallbackImageView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var imageTask: ImageTask?
    private var imageURLString: String?
    private var onSelect: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setUp() {
        clipsToBounds = false
        contentView.clipsToBounds = false

        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.cardBackgroundColor = .clear
        cardView.contentSize = CGSize(
            width: TVPeopleShelfMetrics.cardWidth,
            height: TVPeopleShelfMetrics.cardHeight
        )
        cardView.contentViewInsets = .zero
        cardView.focusSizeIncrease = NSDirectionalEdgeInsets(top: -8, leading: -8, bottom: -8, trailing: -8)
        cardView.clipsToBounds = false
        cardView.contentView.clipsToBounds = false
        cardView.addTarget(self, action: #selector(handleSelect), for: .primaryActionTriggered)
        contentView.addSubview(cardView)
        cardView.installFocusRing(cornerRadius: TVPeopleShelfMetrics.cardWidth / 2)

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = TVPeopleShelfMetrics.cardWidth / 2
        imageView.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        cardView.contentView.addSubview(imageView)

        fallbackImageView.translatesAutoresizingMaskIntoConstraints = false
        fallbackImageView.image = UIImage(systemName: "person")
        fallbackImageView.tintColor = UIColor.white.withAlphaComponent(0.3)
        fallbackImageView.contentMode = .scaleAspectFit
        fallbackImageView.isHidden = true
        cardView.contentView.addSubview(fallbackImageView)

        titleLabel.font = .systemFont(ofSize: 24, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = .systemFont(ofSize: 20)
        subtitleLabel.textColor = UIColor(white: 1, alpha: 0.6)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.translatesAutoresizingMaskIntoConstraints = false
        labels.axis = .vertical
        labels.spacing = 4
        labels.alignment = .center
        contentView.addSubview(labels)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.widthAnchor.constraint(equalToConstant: TVPeopleShelfMetrics.cardWidth),
            cardView.heightAnchor.constraint(equalToConstant: TVPeopleShelfMetrics.cardHeight),

            imageView.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),

            fallbackImageView.centerXAnchor.constraint(equalTo: imageView.centerXAnchor),
            fallbackImageView.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),
            fallbackImageView.widthAnchor.constraint(equalToConstant: 40),
            fallbackImageView.heightAnchor.constraint(equalToConstant: 40),

            labels.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: 20),
            labels.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            labels.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])
    }

    func configure(
        person: BaseItemPerson,
        client: JellyfinClient?,
        onSelect: @escaping () -> Void
    ) {
        self.onSelect = onSelect
        titleLabel.text = person.name ?? Strings.Item.unknownItem
        if let role = person.role, !role.isEmpty {
            subtitleLabel.text = role
        } else {
            subtitleLabel.text = person.type?.rawValue
        }
        subtitleLabel.isHidden = subtitleLabel.text?.isEmpty ?? true

        let url = imageURL(for: person, client: client)
        let urlString = url?.absoluteString
        guard urlString != imageURLString else { return }
        imageURLString = urlString
        imageTask?.cancel()
        imageTask = nil
        imageView.image = nil
        fallbackImageView.isHidden = true

        guard let url, let request = ArtworkImage.request(for: url) else {
            fallbackImageView.isHidden = false
            return
        }

        let task = ImagePipeline.shared.imageTask(with: request)
        task.priority = .high
        imageTask = task
        Task { [weak self] in
            let image = try? await task.image
            guard !Task.isCancelled, let self, self.imageTask === task else { return }
            if let image {
                self.imageView.image = image
                self.fallbackImageView.isHidden = true
            } else {
                self.fallbackImageView.isHidden = false
            }
        }
    }

    private func imageURL(for person: BaseItemPerson, client: JellyfinClient?) -> URL? {
        guard let id = person.id, let client else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.primary.rawValue,
            parameters: .init(fillWidth: 300, fillHeight: 300)
        )
        return client.url(with: request, queryAPIKey: true)
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView.map { $0 === self || $0.isDescendant(of: self) } ?? false
        cardView.setFocusRing(focused, coordinator: coordinator)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageTask?.cancel()
        imageTask = nil
        imageURLString = nil
        imageView.image = nil
        fallbackImageView.isHidden = true
        titleLabel.text = nil
        subtitleLabel.text = nil
        cardView.setFocusRing(false)
        onSelect = nil
    }

    @objc private func handleSelect() {
        onSelect?()
    }
}
