//
//  TVPosterGrid.swift
//  Pelagica
//

import JellyfinAPI
import Nuke
import SwiftUI
import TVUIKit
import UIKit

enum TVPosterGridMetrics {
    static let verticalSpacing: CGFloat = 60
    static let posterHeight = PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
    static var cardHeight: CGFloat {
        let titleHeight = UIFont.systemFont(ofSize: PelagicaTheme.cardTitleSize, weight: .semibold).lineHeight
        let subtitleHeight = UIFont.systemFont(ofSize: PelagicaTheme.cardSubtitleSize).lineHeight
        return posterHeight + PelagicaTheme.cardCaptionSpacing + titleHeight + 2 + subtitleHeight
    }

    static func columnCount(for width: CGFloat) -> Int {
        let spacing = PelagicaTheme.cardSpacing
        let cardWidth = PelagicaTheme.posterWidth
        return max(1, Int((max(width, 1) + spacing) / (cardWidth + spacing)))
    }

    static func contentHeight(
        items: [BaseItemDto],
        isLoadingMore: Bool = false,
        prefetchThreshold: Int = 0,
        width: CGFloat
    ) -> CGFloat {
        guard width > 0 else { return 0 }
        let columnCount = columnCount(for: width)
        let total = items.count + (isLoadingMore ? max(prefetchThreshold, 1) : 0)
        guard total > 0 else { return 0 }
        var height: CGFloat = 0
        var start = 0
        while start < total {
            let end = min(start + columnCount, total)
            let rowItems = items.indices.contains(start) ? Array(items[start..<min(end, items.count)]) : []
            let hasCaptions = rowItems.contains { !CardLabels.areHidden(inShowcase: false, item: $0) }
            height += (hasCaptions ? cardHeight : posterHeight) + verticalSpacing
            start = end
        }
        return max(height - verticalSpacing, 0)
    }
}

/// Library and See All grid, drawn by a UIKit collection view with TVUIKit
/// cards. Keeps cell reuse, prefetching and focus inside UIKit.
struct TVPosterGrid: UIViewControllerRepresentable {
    let items: [BaseItemDto]
    let isLoadingMore: Bool
    let prefetchThreshold: Int
    let client: JellyfinClient?
    let displayScale: CGFloat
    var detailText: (BaseItemDto) -> String = { item in
        item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
    }
    var isScrollEnabled: Bool = true
    let onSelect: (BaseItemDto) -> Void
    let onDisplay: (BaseItemDto, Int) -> Void

    func makeUIViewController(context: Context) -> TVPosterGridViewController {
        let controller = TVPosterGridViewController()
        controller.update(
            items: items,
            isLoadingMore: isLoadingMore,
            prefetchThreshold: prefetchThreshold,
            client: client,
            displayScale: displayScale,
            detailText: detailText,
            isScrollEnabled: isScrollEnabled,
            onSelect: onSelect,
            onDisplay: onDisplay
        )
        return controller
    }

    func updateUIViewController(_ controller: TVPosterGridViewController, context: Context) {
        controller.update(
            items: items,
            isLoadingMore: isLoadingMore,
            prefetchThreshold: prefetchThreshold,
            client: client,
            displayScale: displayScale,
            detailText: detailText,
            isScrollEnabled: isScrollEnabled,
            onSelect: onSelect,
            onDisplay: onDisplay
        )
    }
}

final class TVPosterGridViewController: UIViewController, UICollectionViewDelegate {
    nonisolated private enum Section: Hashable {
        case row(Int)
    }

    nonisolated private enum GridItem: Hashable {
        case item(BaseItemDto)
        case skeleton(Int)
    }

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, GridItem>!
    private var lastLayoutWidth: CGFloat = 0
    private var columns = 6
    private var rowHeights: [CGFloat] = []

    private var items: [BaseItemDto] = []
    private var isLoadingMore = false
    private var prefetchThreshold = 8
    private var client: JellyfinClient?
    private var displayScale: CGFloat = 1
    private var detailText: (BaseItemDto) -> String = { item in
        item.premiereDate.map { String(Calendar.current.component(.year, from: $0)) } ?? ""
    }
    private var isScrollEnabled = true
    private var onSelect: (BaseItemDto) -> Void = { _ in }
    private var onDisplay: (BaseItemDto, Int) -> Void = { _, _ in }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: makeLayout())
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.delegate = self
        collectionView.remembersLastFocusedIndexPath = true
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.register(TVPosterCell.self, forCellWithReuseIdentifier: TVPosterCell.reuseIdentifier)
        collectionView.register(TVSkeletonPosterCell.self, forCellWithReuseIdentifier: TVSkeletonPosterCell.reuseIdentifier)

        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        self.collectionView = collectionView
        collectionView.isScrollEnabled = isScrollEnabled
        collectionView.clipsToBounds = isScrollEnabled

        dataSource = UICollectionViewDiffableDataSource<Section, GridItem>(collectionView: collectionView) { [weak self] collectionView, indexPath, identifier in
            guard let self else { return nil }
            switch identifier {
            case .item(let item):
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: TVPosterCell.reuseIdentifier,
                    for: indexPath
                ) as! TVPosterCell
                cell.configure(
                    item: item,
                    subtitle: self.detailText(item),
                    client: self.client,
                    displayScale: self.displayScale,
                    onSelect: { [weak self] in self?.select(item) }
                )
                return cell
            case .skeleton:
                return collectionView.dequeueReusableCell(
                    withReuseIdentifier: TVSkeletonPosterCell.reuseIdentifier,
                    for: indexPath
                )
            }
        }

        applySnapshot()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard abs(view.bounds.width - lastLayoutWidth) > 0.5 else { return }
        lastLayoutWidth = view.bounds.width
        let newColumns = TVPosterGridMetrics.columnCount(for: view.bounds.width)
        if newColumns != columns {
            columns = newColumns
            applySnapshot()
        }
        collectionView.collectionViewLayout.invalidateLayout()
    }

    func update(
        items: [BaseItemDto],
        isLoadingMore: Bool,
        prefetchThreshold: Int,
        client: JellyfinClient?,
        displayScale: CGFloat,
        detailText: @escaping (BaseItemDto) -> String,
        isScrollEnabled: Bool,
        onSelect: @escaping (BaseItemDto) -> Void,
        onDisplay: @escaping (BaseItemDto, Int) -> Void
    ) {
        self.items = items
        self.isLoadingMore = isLoadingMore
        self.prefetchThreshold = prefetchThreshold
        self.client = client
        self.displayScale = displayScale
        self.detailText = detailText
        self.isScrollEnabled = isScrollEnabled
        self.onSelect = onSelect
        self.onDisplay = onDisplay
        if isViewLoaded {
            collectionView.isScrollEnabled = isScrollEnabled
            collectionView.clipsToBounds = isScrollEnabled
            applySnapshot()
        }
    }

    private func makeRows(columns: Int) -> [[GridItem]] {
        let columnCount = max(columns, 1)
        var entries = items.map(GridItem.item)
        if isLoadingMore {
            entries.append(contentsOf: (0..<max(prefetchThreshold, 1)).map(GridItem.skeleton))
        }
        return stride(from: 0, to: entries.count, by: columnCount).map { start in
            Array(entries[start..<min(start + columnCount, entries.count)])
        }
    }

    private func rowHeight(for row: [GridItem]) -> CGFloat {
        let hasCaptions = row.contains { entry in
            guard case .item(let item) = entry else { return false }
            return !CardLabels.areHidden(inShowcase: false, item: item)
        }
        return hasCaptions ? TVPosterGridMetrics.cardHeight : TVPosterGridMetrics.posterHeight
    }

    private func applySnapshot() {
        guard dataSource != nil else { return }
        let rows = makeRows(columns: columns)
        rowHeights = rows.map(rowHeight)

        var snapshot = NSDiffableDataSourceSnapshot<Section, GridItem>()
        for (index, row) in rows.enumerated() {
            let section = Section.row(index)
            snapshot.appendSections([section])
            snapshot.appendItems(row, toSection: section)
        }
        dataSource.apply(snapshot, animatingDifferences: false)
        collectionView.collectionViewLayout.invalidateLayout()
    }

    private func makeLayout() -> UICollectionViewLayout {
        let spacing = PelagicaTheme.cardSpacing
        let cardWidth = PelagicaTheme.posterWidth

        return UICollectionViewCompositionalLayout { [weak self] sectionIndex, _ in
            guard let self else { return nil }
            let rowHeight = self.rowHeights.indices.contains(sectionIndex)
                ? self.rowHeights[sectionIndex]
                : TVPosterGridMetrics.posterHeight

            let itemSize = NSCollectionLayoutSize(
                widthDimension: .absolute(cardWidth),
                heightDimension: .absolute(rowHeight)
            )
            let item = NSCollectionLayoutItem(layoutSize: itemSize)
            let groupSize = NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1.0),
                heightDimension: .absolute(rowHeight)
            )
            let group = NSCollectionLayoutGroup.horizontal(
                layoutSize: groupSize,
                repeatingSubitem: item,
                count: self.columns
            )
            group.interItemSpacing = .flexible(spacing)

            let section = NSCollectionLayoutSection(group: group)
            section.contentInsets = NSDirectionalEdgeInsets(
                top: 0,
                leading: 0,
                bottom: TVPosterGridMetrics.verticalSpacing,
                trailing: 0
            )
            return section
        }
    }

    private func select(_ item: BaseItemDto) {
        onSelect(item)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let identifier = dataSource.itemIdentifier(for: indexPath),
              case .item(let item) = identifier else { return }
        collectionView.deselectItem(at: indexPath, animated: false)
        select(item)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        willDisplay cell: UICollectionViewCell,
        forItemAt indexPath: IndexPath
    ) {
        guard let identifier = dataSource.itemIdentifier(for: indexPath),
              case .item(let item) = identifier else { return }
        let index = indexPath.section * max(columns, 1) + indexPath.item
        guard index < items.count else { return }
        onDisplay(item, index)
    }
}

final class TVPosterCell: UICollectionViewCell {
    static let reuseIdentifier = "TVPosterCell"

    private static let posterWidth = PelagicaTheme.posterWidth
    private static let posterHeight = PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio

    private let cardView = PelagicaCardView()
    private let posterImageView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let badgeView = UIImageView()
    private var imageTask: ImageTask?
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
        cardView.contentSize = CGSize(width: Self.posterWidth, height: Self.posterHeight)
        cardView.contentViewInsets = .zero
        cardView.focusSizeIncrease = NSDirectionalEdgeInsets(top: -8, leading: -8, bottom: -8, trailing: -8)
        cardView.clipsToBounds = false
        cardView.contentView.clipsToBounds = false
        cardView.addTarget(self, action: #selector(handleSelect), for: .primaryActionTriggered)
        contentView.addSubview(cardView)
        cardView.installFocusRing(cornerRadius: PelagicaTheme.cardCornerRadius)

        posterImageView.translatesAutoresizingMaskIntoConstraints = false
        posterImageView.contentMode = .scaleAspectFill
        posterImageView.clipsToBounds = true
        posterImageView.layer.cornerRadius = PelagicaTheme.cardCornerRadius
        posterImageView.layer.cornerCurve = .continuous
        posterImageView.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        cardView.contentView.addSubview(posterImageView)

        badgeView.translatesAutoresizingMaskIntoConstraints = false
        badgeView.image = UIImage(systemName: "checkmark.circle.fill")
        badgeView.tintColor = UIColor(red: 0.19, green: 0.78, blue: 0.35, alpha: 1)
        badgeView.contentMode = .scaleAspectFit
        cardView.contentView.addSubview(badgeView)

        titleLabel.font = .systemFont(ofSize: PelagicaTheme.cardTitleSize, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = .systemFont(ofSize: PelagicaTheme.cardSubtitleSize)
        subtitleLabel.textColor = UIColor(white: 1, alpha: 0.6)
        subtitleLabel.numberOfLines = 1
        subtitleLabel.lineBreakMode = .byTruncatingTail

        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.translatesAutoresizingMaskIntoConstraints = false
        labels.axis = .vertical
        labels.spacing = 2
        labels.alignment = .leading
        contentView.addSubview(labels)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.widthAnchor.constraint(equalToConstant: Self.posterWidth),
            cardView.heightAnchor.constraint(equalToConstant: Self.posterHeight),

            posterImageView.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            posterImageView.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),

            labels.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: PelagicaTheme.cardCaptionSpacing),
            labels.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            labels.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),

            badgeView.topAnchor.constraint(equalTo: posterImageView.topAnchor, constant: PelagicaTheme.watchedBadgeInset),
            badgeView.trailingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: -PelagicaTheme.watchedBadgeInset),
            badgeView.widthAnchor.constraint(equalToConstant: PelagicaTheme.watchedBadgeSize),
            badgeView.heightAnchor.constraint(equalToConstant: PelagicaTheme.watchedBadgeSize),
        ])
    }

    func configure(
        item: BaseItemDto,
        subtitle: String,
        client: JellyfinClient?,
        displayScale: CGFloat,
        onSelect: @escaping () -> Void
    ) {
        self.onSelect = onSelect
        imageTask?.cancel()
        imageTask = nil
        posterImageView.image = nil

        let hidesLabels = CardLabels.areHidden(inShowcase: false, item: item)
        titleLabel.text = item.name ?? Strings.Common.noTitle
        subtitleLabel.text = subtitle
        titleLabel.isHidden = hidesLabels
        subtitleLabel.isHidden = hidesLabels || subtitle.isEmpty
        badgeView.isHidden = item.userData?.isPlayed != true

        guard let client,
              let url = ArtworkURL.card(
                  for: item,
                  client: client,
                  pixelWidth: Int((Self.posterWidth * displayScale).rounded()),
                  pixelHeight: Int((Self.posterHeight * displayScale).rounded())
              ),
              let request = ArtworkImage.request(for: url) else { return }

        let task = ImagePipeline.shared.imageTask(with: request)
        task.priority = .high
        imageTask = task
        Task { [weak self] in
            let image = try? await task.image
            guard !Task.isCancelled, let self, self.imageTask === task else { return }
            if let image {
                self.posterImageView.image = image
            }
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
        posterImageView.image = nil
        titleLabel.text = nil
        subtitleLabel.text = nil
        badgeView.isHidden = true
        cardView.setFocusRing(false)
        onSelect = nil
    }

    @objc private func handleSelect() {
        onSelect?()
    }
}

final class TVSkeletonPosterCell: UICollectionViewCell {
    static let reuseIdentifier = "TVSkeletonPosterCell"

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.clipsToBounds = false

        let placeholder = UIView()
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        placeholder.layer.cornerRadius = PelagicaTheme.cardCornerRadius
        placeholder.layer.cornerCurve = .continuous
        contentView.addSubview(placeholder)

        NSLayoutConstraint.activate([
            placeholder.topAnchor.constraint(equalTo: contentView.topAnchor),
            placeholder.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            placeholder.widthAnchor.constraint(equalToConstant: PelagicaTheme.posterWidth),
            placeholder.heightAnchor.constraint(
                equalToConstant: PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
            ),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
