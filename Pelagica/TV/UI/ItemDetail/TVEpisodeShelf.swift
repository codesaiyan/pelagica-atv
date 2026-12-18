//
//  TVEpisodeShelf.swift
//  Pelagica
//
//  Episode row drawn by a horizontal UIKit collection view with TVUIKit cards.
//

import JellyfinAPI
import Nuke
import SwiftUI
import TVUIKit
import UIKit

enum TVEpisodeShelfMetrics {
    static let cardWidth: CGFloat = 420
    static let artworkWidth: CGFloat = 406
    static let artworkHeight: CGFloat = artworkWidth * 9 / 16
    static let spacing: CGFloat = 32
    static let height: CGFloat = {
        let titleHeight = UIFont.systemFont(ofSize: 24, weight: .semibold).lineHeight
        let overviewHeight = UIFont.systemFont(ofSize: 20).lineHeight * 2
        let metadataHeight = UIFont.systemFont(ofSize: 18, weight: .medium).lineHeight
        return artworkHeight + 16 + titleHeight + 16 + overviewHeight + 16 + metadataHeight
    }()
}

struct TVEpisodeShelf: UIViewControllerRepresentable {
    let episodes: [BaseItemDto]
    let horizontalInset: CGFloat
    let focusEpisodeID: String?
    let pendingFocusEpisodeID: String?
    let playTargetEpisodeID: String?
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocusHandled: () -> Void
    let onPlay: (BaseItemDto) -> Void
    let onTogglePlayed: (BaseItemDto) -> Void

    func makeUIViewController(context: Context) -> TVEpisodeShelfViewController {
        let controller = TVEpisodeShelfViewController()
        controller.update(
            episodes: episodes,
            horizontalInset: horizontalInset,
            focusEpisodeID: focusEpisodeID,
            pendingFocusEpisodeID: pendingFocusEpisodeID,
            playTargetEpisodeID: playTargetEpisodeID,
            client: client,
            displayScale: displayScale,
            onFocusHandled: onFocusHandled,
            onPlay: onPlay,
            onTogglePlayed: onTogglePlayed
        )
        return controller
    }

    func updateUIViewController(_ controller: TVEpisodeShelfViewController, context: Context) {
        controller.update(
            episodes: episodes,
            horizontalInset: horizontalInset,
            focusEpisodeID: focusEpisodeID,
            pendingFocusEpisodeID: pendingFocusEpisodeID,
            playTargetEpisodeID: playTargetEpisodeID,
            client: client,
            displayScale: displayScale,
            onFocusHandled: onFocusHandled,
            onPlay: onPlay,
            onTogglePlayed: onTogglePlayed
        )
    }
}

final class TVEpisodeShelfViewController: UIViewController, UICollectionViewDelegate {
    nonisolated private enum Section: Hashable {
        case main
    }

    nonisolated private enum ItemID: Hashable {
        case episode(String)
    }

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, ItemID>!
    private var entries: [(id: ItemID, episode: BaseItemDto)] = []
    private var entriesByID: [ItemID: BaseItemDto] = [:]
    private var currentIDs: [ItemID] = []
    private var lastInset: CGFloat = -1
    private var lastFocusEpisodeID: String?
    private var lastPendingFocusEpisodeID: String?
    private var pendingFocusTarget: ItemID?
    private var pendingFirstFocus = false
    private var lastSelection: (id: ItemID, time: Date)?

    private var horizontalInset: CGFloat = 0
    private var playTargetEpisodeID: String?
    private var client: JellyfinClient?
    private var displayScale: CGFloat = 1
    private var onFocusHandled: () -> Void = {}
    private var onPlay: (BaseItemDto) -> Void = { _ in }
    private var onTogglePlayed: (BaseItemDto) -> Void = { _ in }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if pendingFirstFocus,
           let target = pendingFocusTarget,
           let itemIndex = currentIDs.firstIndex(of: target),
           let cell = collectionView.cellForItem(at: IndexPath(item: itemIndex, section: 0)) as? TVEpisodeCell {
            return [cell.focusView]
        }
        return [collectionView]
    }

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
        collectionView.register(TVEpisodeCell.self, forCellWithReuseIdentifier: TVEpisodeCell.reuseIdentifier)

        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        self.collectionView = collectionView

        dataSource = UICollectionViewDiffableDataSource<Section, ItemID>(collectionView: collectionView) { [weak self] collectionView, indexPath, identifier in
            guard let self, let episode = self.entriesByID[identifier] else { return nil }
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: TVEpisodeCell.reuseIdentifier,
                for: indexPath
            ) as! TVEpisodeCell
            cell.configure(
                episode: episode,
                client: self.client,
                displayScale: self.displayScale,
                onPlay: { [weak self] in self?.select(identifier) },
                onTogglePlayed: { [weak self] in self?.onTogglePlayed(episode) }
            )
            return cell
        }
        applySnapshot(reconfigure: false)
    }

    func update(
        episodes: [BaseItemDto],
        horizontalInset: CGFloat,
        focusEpisodeID: String?,
        pendingFocusEpisodeID: String?,
        playTargetEpisodeID: String?,
        client: JellyfinClient?,
        displayScale: CGFloat,
        onFocusHandled: @escaping () -> Void,
        onPlay: @escaping (BaseItemDto) -> Void,
        onTogglePlayed: @escaping (BaseItemDto) -> Void
    ) {
        let layoutChanged = abs(lastInset - horizontalInset) > 0.5
        lastInset = horizontalInset
        self.horizontalInset = horizontalInset
        let playTargetChanged = self.playTargetEpisodeID != playTargetEpisodeID
        self.playTargetEpisodeID = playTargetEpisodeID
        self.client = client
        self.displayScale = displayScale
        self.onFocusHandled = onFocusHandled
        self.onPlay = onPlay
        self.onTogglePlayed = onTogglePlayed

        let previousEpisodes = entries.map(\.episode)
        let previousIDs = currentIDs
        var seen = Set<ItemID>()
        var newEntries: [(id: ItemID, episode: BaseItemDto)] = []
        for (index, episode) in episodes.enumerated() {
            let base = episode.id ?? "episode-\(index)-\(episode.name ?? "")"
            var id = ItemID.episode(base)
            if seen.contains(id) {
                id = .episode("\(base)-\(index)")
            }
            seen.insert(id)
            newEntries.append((id, episode))
        }
        entries = newEntries
        entriesByID = Dictionary(uniqueKeysWithValues: newEntries.map { ($0.id, $0.episode) })
        currentIDs = newEntries.map(\.id)
        let idsChanged = currentIDs != previousIDs
        let contentChanged = previousEpisodes != episodes || playTargetChanged

        guard isViewLoaded else { return }
        if layoutChanged {
            collectionView.collectionViewLayout.invalidateLayout()
        }
        if idsChanged {
            applySnapshot(reconfigure: false)
            scrollToEpisode(focusEpisodeID)
        } else if contentChanged {
            applySnapshot(reconfigure: true)
        }

        if focusEpisodeID != lastFocusEpisodeID {
            lastFocusEpisodeID = focusEpisodeID
            scrollToEpisode(focusEpisodeID)
        }

        if pendingFocusEpisodeID != lastPendingFocusEpisodeID {
            lastPendingFocusEpisodeID = pendingFocusEpisodeID
            if let pendingFocusEpisodeID {
                focusEpisode(pendingFocusEpisodeID)
            }
        }
    }

    private func applySnapshot(reconfigure: Bool) {
        guard dataSource != nil else { return }
        if reconfigure, !currentIDs.isEmpty, dataSource.snapshot().itemIdentifiers == currentIDs {
            var snapshot = dataSource.snapshot()
            snapshot.reconfigureItems(snapshot.itemIdentifiers)
            dataSource.apply(snapshot, animatingDifferences: false)
            return
        }
        var snapshot = NSDiffableDataSourceSnapshot<Section, ItemID>()
        snapshot.appendSections([.main])
        snapshot.appendItems(currentIDs, toSection: .main)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] _, _ in
            guard let self else { return nil }
            let size = NSCollectionLayoutSize(
                widthDimension: .absolute(TVEpisodeShelfMetrics.cardWidth),
                heightDimension: .absolute(TVEpisodeShelfMetrics.height)
            )
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = TVEpisodeShelfMetrics.spacing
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

    private func scrollToEpisode(_ episodeID: String?) {
        guard let episodeID,
              let itemIndex = currentIDs.firstIndex(of: .episode(episodeID)),
              collectionView.numberOfSections > 0
        else { return }
        collectionView.layoutIfNeeded()
        collectionView.scrollToItem(
            at: IndexPath(item: itemIndex, section: 0),
            at: .centeredHorizontally,
            animated: false
        )
    }

    private func focusEpisode(_ episodeID: String) {
        let target = ItemID.episode(episodeID)
        guard entriesByID[target] != nil else { return }
        scrollToEpisode(episodeID)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, let itemIndex = self.currentIDs.firstIndex(of: target) else { return }
            self.collectionView.layoutIfNeeded()
            self.scrollToEpisode(episodeID)
            self.pendingFocusTarget = target
            self.pendingFirstFocus = true
            if let cell = self.collectionView.cellForItem(at: IndexPath(item: itemIndex, section: 0)) as? TVEpisodeCell,
               let focusSystem = UIFocusSystem.focusSystem(for: cell.focusView) {
                focusSystem.requestFocusUpdate(to: cell.focusView)
                focusSystem.updateFocusIfNeeded()
            } else {
                self.setNeedsFocusUpdate()
                self.updateFocusIfNeeded()
            }
            self.pendingFirstFocus = false
            self.onFocusHandled()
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
        guard let episode = entriesByID[id] else { return }
        onPlay(episode)
    }
}

final class TVEpisodeCell: UICollectionViewCell, UIContextMenuInteractionDelegate {
    static let reuseIdentifier = "TVEpisodeCell"

    private let cardView = PelagicaCardView()
    private let artworkView = UIView()
    private let imageView = UIImageView()
    private let fallbackImageView = UIImageView()
    private let durationContainer = UIView()
    private let durationLabel = UILabel()
    private let watchedBadgeView = UIImageView()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private let titleLabel = UILabel()
    private let overviewLabel = UILabel()
    private let metadataLabel = UILabel()
    private var progressFillWidth: NSLayoutConstraint!
    private var imageTask: ImageTask?
    private var imageURLString: String?
    private var isPlayed = false
    private var onPlay: (() -> Void)?
    private var onTogglePlayed: (() -> Void)?

    var focusView: UIView { cardView }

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
            width: TVEpisodeShelfMetrics.artworkWidth,
            height: TVEpisodeShelfMetrics.artworkHeight
        )
        cardView.contentViewInsets = .zero
        cardView.focusSizeIncrease = NSDirectionalEdgeInsets(top: -8, leading: -8, bottom: -8, trailing: -8)
        cardView.clipsToBounds = false
        cardView.contentView.clipsToBounds = false
        cardView.addTarget(self, action: #selector(handlePlay), for: .primaryActionTriggered)
        contentView.addSubview(cardView)
        cardView.installFocusRing(cornerRadius: 12)

        artworkView.translatesAutoresizingMaskIntoConstraints = false
        artworkView.clipsToBounds = true
        artworkView.layer.cornerRadius = 12
        artworkView.layer.cornerCurve = .continuous
        artworkView.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        cardView.contentView.addSubview(artworkView)
        artworkView.addInteraction(UIContextMenuInteraction(delegate: self))

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        artworkView.addSubview(imageView)

        fallbackImageView.translatesAutoresizingMaskIntoConstraints = false
        fallbackImageView.image = UIImage(systemName: "film")
        fallbackImageView.tintColor = UIColor.white.withAlphaComponent(0.3)
        fallbackImageView.contentMode = .scaleAspectFit
        fallbackImageView.isHidden = true
        artworkView.addSubview(fallbackImageView)

        durationContainer.translatesAutoresizingMaskIntoConstraints = false
        durationContainer.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        durationContainer.layer.cornerRadius = 14
        durationContainer.isHidden = true
        artworkView.addSubview(durationContainer)

        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        durationLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        durationLabel.textColor = .white
        durationLabel.numberOfLines = 1
        durationContainer.addSubview(durationLabel)

        watchedBadgeView.translatesAutoresizingMaskIntoConstraints = false
        watchedBadgeView.image = UIImage(systemName: "checkmark.circle.fill")
        watchedBadgeView.tintColor = UIColor(PelagicaTheme.watchedGreen)
        watchedBadgeView.contentMode = .scaleAspectFit
        watchedBadgeView.isHidden = true
        artworkView.addSubview(watchedBadgeView)

        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        progressTrack.layer.zPosition = 2
        artworkView.addSubview(progressTrack)

        progressFill.translatesAutoresizingMaskIntoConstraints = false
        progressFill.backgroundColor = .white
        progressTrack.addSubview(progressFill)
        progressFillWidth = progressFill.widthAnchor.constraint(equalToConstant: 0)

        titleLabel.font = .systemFont(ofSize: 24, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        overviewLabel.font = .systemFont(ofSize: 20)
        overviewLabel.textColor = UIColor(white: 1, alpha: 0.6)
        overviewLabel.numberOfLines = 2
        overviewLabel.lineBreakMode = .byTruncatingTail

        metadataLabel.font = .systemFont(ofSize: 18, weight: .medium)
        metadataLabel.textColor = UIColor(white: 1, alpha: 0.7)
        metadataLabel.numberOfLines = 1
        metadataLabel.lineBreakMode = .byTruncatingTail

        let labels = UIStackView(arrangedSubviews: [titleLabel, overviewLabel, metadataLabel])
        labels.translatesAutoresizingMaskIntoConstraints = false
        labels.axis = .vertical
        labels.spacing = 16
        labels.alignment = .leading
        contentView.addSubview(labels)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(
                equalTo: contentView.leadingAnchor,
                constant: (TVEpisodeShelfMetrics.cardWidth - TVEpisodeShelfMetrics.artworkWidth) / 2
            ),
            cardView.widthAnchor.constraint(equalToConstant: TVEpisodeShelfMetrics.artworkWidth),
            cardView.heightAnchor.constraint(equalToConstant: TVEpisodeShelfMetrics.artworkHeight),

            artworkView.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            artworkView.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            artworkView.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            artworkView.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),

            imageView.topAnchor.constraint(equalTo: artworkView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: artworkView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: artworkView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: artworkView.bottomAnchor),

            fallbackImageView.centerXAnchor.constraint(equalTo: artworkView.centerXAnchor),
            fallbackImageView.centerYAnchor.constraint(equalTo: artworkView.centerYAnchor),
            fallbackImageView.widthAnchor.constraint(equalToConstant: 40),
            fallbackImageView.heightAnchor.constraint(equalToConstant: 40),

            durationContainer.topAnchor.constraint(equalTo: artworkView.topAnchor, constant: 10),
            durationContainer.trailingAnchor.constraint(equalTo: artworkView.trailingAnchor, constant: -10),
            durationContainer.heightAnchor.constraint(equalToConstant: 28),

            watchedBadgeView.topAnchor.constraint(equalTo: artworkView.topAnchor, constant: 10),
            watchedBadgeView.leadingAnchor.constraint(equalTo: artworkView.leadingAnchor, constant: 10),
            watchedBadgeView.widthAnchor.constraint(equalToConstant: 32),
            watchedBadgeView.heightAnchor.constraint(equalToConstant: 32),

            durationLabel.leadingAnchor.constraint(equalTo: durationContainer.leadingAnchor, constant: 10),
            durationLabel.trailingAnchor.constraint(equalTo: durationContainer.trailingAnchor, constant: -10),
            durationLabel.centerYAnchor.constraint(equalTo: durationContainer.centerYAnchor),

            progressTrack.leadingAnchor.constraint(equalTo: artworkView.leadingAnchor),
            progressTrack.trailingAnchor.constraint(equalTo: artworkView.trailingAnchor),
            progressTrack.bottomAnchor.constraint(equalTo: artworkView.bottomAnchor),
            progressTrack.heightAnchor.constraint(equalToConstant: 5),

            progressFill.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            progressFill.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            progressFill.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor),
            progressFillWidth,

            labels.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: 16),
            labels.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 7),
            labels.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -7),
        ])
    }

    func configure(
        episode: BaseItemDto,
        client: JellyfinClient?,
        displayScale: CGFloat,
        onPlay: @escaping () -> Void,
        onTogglePlayed: @escaping () -> Void
    ) {
        self.onPlay = onPlay
        self.onTogglePlayed = onTogglePlayed
        isPlayed = episode.userData?.isPlayed ?? false
        watchedBadgeView.isHidden = !isPlayed

        titleLabel.text = episodeTitle(episode)
        overviewLabel.text = episode.overview
        overviewLabel.isHidden = (episode.overview ?? "").isEmpty
        metadataLabel.text = metadataText(episode)

        if let durationText = durationText(episode) {
            durationLabel.text = durationText
            durationContainer.isHidden = false
        } else {
            durationContainer.isHidden = true
        }

        let progress = progressValue(episode)
        progressFillWidth.constant = TVEpisodeShelfMetrics.artworkWidth * CGFloat(progress / 100)
        progressTrack.isHidden = episode.runTimeTicks == nil && episode.userData?.isPlayed != true

        let url = imageURL(episode: episode, client: client)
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

    private func episodeTitle(_ episode: BaseItemDto) -> String {
        let number = episode.indexNumber.map { "\($0). " } ?? ""
        return number + (episode.name ?? Strings.Common.noTitle)
    }

    private func metadataText(_ episode: BaseItemDto) -> String {
        var parts: [String] = []
        if let season = episode.parentIndexNumber, let number = episode.indexNumber {
            parts.append(Strings.Item.seasonEpisode(season, number))
        }
        if let rating = episode.communityRating {
            parts.append("★ " + String(format: "%.1f", rating))
        }
        if let airDate = episode.premiereDate {
            parts.append(airDate.formatted(date: .long, time: .omitted))
        }
        return parts.joined(separator: "   ")
    }

    private func durationText(_ episode: BaseItemDto) -> String? {
        guard let ticks = episode.runTimeTicks else { return nil }
        let minutes = Int(Double(ticks) / 600_000_000)
        return "\(minutes)m"
    }

    private func progressValue(_ episode: BaseItemDto) -> Double {
        let watched = episode.userData?.playbackPositionTicks ?? 0
        let runtime = episode.runTimeTicks ?? 0
        let hasPlayed = episode.userData?.isPlayed ?? false
        if hasPlayed && watched <= 0 { return 100 }
        guard runtime > 0 else { return 0 }
        return min(max(Double(watched) / Double(runtime) * 100, 0), 100)
    }

    private func imageURL(episode: BaseItemDto, client: JellyfinClient?) -> URL? {
        guard let id = episode.id, let client else { return nil }
        let request = Paths.getItemImage(
            itemID: id,
            imageType: ImageType.primary.rawValue,
            parameters: .init(width: 840, height: 473, tag: episode.imageTags?["Primary"])
        )
        return client.url(with: request, queryAPIKey: true)
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            let title = self.isPlayed ? Strings.Item.markAsUnplayed : Strings.Item.markAsPlayed
            let image = UIImage(systemName: self.isPlayed ? "eye.slash" : "eye")
            let action = UIAction(title: title, image: image) { [weak self] _ in
                self?.onTogglePlayed?()
            }
            return UIMenu(title: "", children: [action])
        }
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
        durationContainer.isHidden = true
        watchedBadgeView.isHidden = true
        progressTrack.isHidden = true
        progressFillWidth.constant = 0
        titleLabel.text = nil
        overviewLabel.text = nil
        metadataLabel.text = nil
        cardView.setFocusRing(false)
        onPlay = nil
        onTogglePlayed = nil
    }

    @objc private func handlePlay() {
        onPlay?()
    }
}
