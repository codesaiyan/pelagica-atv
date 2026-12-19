//
//  TVHomeShelf.swift
//  Pelagica
//
//  Home shelf rows drawn by a horizontal UIKit collection view with TVUIKit
//  cards. The showcase keeps the row motion and mask in SwiftUI.
//

import Combine
import JellyfinAPI
import Nuke
import SwiftUI
import TVUIKit
import UIKit

enum TVHomeShelfKind: Equatable {
    case poster
    case landscape
}

enum TVHomeShelfMetrics {
    static let railVerticalPadding: CGFloat = 16
    static let posterWidth = PelagicaTheme.posterWidth
    static let posterHeight = PelagicaTheme.posterWidth / PelagicaTheme.posterAspectRatio
    static let landscapeWidth = PelagicaTheme.continueWatchingWidth
    static let landscapeHeight = PelagicaTheme.continueWatchingWidth / PelagicaTheme.landscapeAspectRatio
    static let cardHeight: CGFloat = {
        let titleHeight = UIFont.systemFont(ofSize: PelagicaTheme.cardTitleSize, weight: .semibold).lineHeight
        let subtitleHeight = UIFont.systemFont(ofSize: PelagicaTheme.cardSubtitleSize).lineHeight
        return posterHeight + PelagicaTheme.cardCaptionSpacing + titleHeight + 2 + subtitleHeight
    }()
    static let seeAllHeight: CGFloat = {
        let lineHeight = UIFont.systemFont(ofSize: 20, weight: .medium).lineHeight
        return posterHeight + 25 + lineHeight * 2 + 10
    }()

    static func contentHeight(
        items: [BaseItemDto],
        kind: TVHomeShelfKind,
        hasSeeAll: Bool
    ) -> CGFloat {
        switch kind {
        case .poster:
            let hasCaptions = items.contains { !CardLabels.areHidden(inShowcase: false, item: $0) }
            let posterHeight = hasCaptions ? cardHeight : self.posterHeight
            return hasSeeAll ? max(posterHeight, seeAllHeight) : posterHeight
        case .landscape:
            return landscapeHeight
        }
    }
}

struct TVHomeShelfRow: View {
    let title: String
    let horizontalInset: CGFloat
    var trailingInset: CGFloat? = nil
    let items: [BaseItemDto]
    let kind: TVHomeShelfKind
    let detailText: (BaseItemDto) -> String
    var titleFontSize: CGFloat = PelagicaTheme.rowHeadingSize
    let showsSeeAll: Bool
    let focusRequest: Int
    let isFocusEnabled: Bool
    var rowFocus: HomeRowsFocusCoordinator? = nil
    var rowIndex: Int = 0
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto?) -> Void
    let onSelect: (BaseItemDto) -> Void
    let onSeeAll: () -> Void

    private var contentHeight: CGFloat {
        TVHomeShelfMetrics.contentHeight(
            items: items,
            kind: kind,
            hasSeeAll: showsSeeAll
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: titleFontSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.leading, horizontalInset)
                    .padding(.trailing, trailingInset ?? horizontalInset)
            }

            TVHomeShelf(
                items: items,
                kind: kind,
                detailText: detailText,
                showsSeeAll: showsSeeAll,
                itemHeight: contentHeight,
                horizontalInset: horizontalInset,
                trailingInset: trailingInset ?? horizontalInset,
                focusRequest: focusRequest,
                isFocusEnabled: isFocusEnabled,
                rowFocus: rowFocus,
                rowIndex: rowIndex,
                client: client,
                displayScale: displayScale,
                onFocus: onFocus,
                onSelect: onSelect,
                onSeeAll: onSeeAll
            )
            .frame(height: contentHeight + 2 * TVHomeShelfMetrics.railVerticalPadding)
        }
    }
}

struct TVHomeShelf: UIViewControllerRepresentable {
    let items: [BaseItemDto]
    let kind: TVHomeShelfKind
    let detailText: (BaseItemDto) -> String
    let showsSeeAll: Bool
    let itemHeight: CGFloat
    let horizontalInset: CGFloat
    var trailingInset: CGFloat? = nil
    let focusRequest: Int
    let isFocusEnabled: Bool
    var rowFocus: HomeRowsFocusCoordinator? = nil
    var rowIndex: Int = 0
    let client: JellyfinClient?
    let displayScale: CGFloat
    let onFocus: (BaseItemDto?) -> Void
    let onSelect: (BaseItemDto) -> Void
    let onSeeAll: () -> Void

    func makeUIViewController(context: Context) -> TVHomeShelfViewController {
        let controller = TVHomeShelfViewController()
        controller.update(
            items: items,
            kind: kind,
            detailText: detailText,
            showsSeeAll: showsSeeAll,
            itemHeight: itemHeight,
            horizontalInset: horizontalInset,
            trailingInset: trailingInset ?? horizontalInset,
            focusRequest: focusRequest,
            isFocusEnabled: isFocusEnabled,
            rowFocus: rowFocus,
            rowIndex: rowIndex,
            client: client,
            displayScale: displayScale,
            onFocus: onFocus,
            onSelect: onSelect,
            onSeeAll: onSeeAll
        )
        return controller
    }

    func updateUIViewController(_ controller: TVHomeShelfViewController, context: Context) {
        controller.update(
            items: items,
            kind: kind,
            detailText: detailText,
            showsSeeAll: showsSeeAll,
            itemHeight: itemHeight,
            horizontalInset: horizontalInset,
            trailingInset: trailingInset ?? horizontalInset,
            focusRequest: focusRequest,
            isFocusEnabled: isFocusEnabled,
            rowFocus: rowFocus,
            rowIndex: rowIndex,
            client: client,
            displayScale: displayScale,
            onFocus: onFocus,
            onSelect: onSelect,
            onSeeAll: onSeeAll
        )
    }

    static func dismantleUIViewController(_ controller: TVHomeShelfViewController, coordinator: ()) {
        controller.unregisterRow()
    }
}

final class TVHomeShelfViewController: UIViewController, UICollectionViewDelegate {
    nonisolated private enum Section: Hashable {
        case main
    }

    nonisolated private enum ItemID: Hashable {
        case item(String)
        case seeAll
    }

    private struct Entry: Equatable {
        let id: ItemID
        let item: BaseItemDto?
    }

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, ItemID>!
    private var entries: [Entry] = []
    private var entriesByID: [ItemID: Entry] = [:]
    private var currentIDs: [ItemID] = []
    private var lastSelection: (id: ItemID, time: Date)?
    private var lastFocusRequest = 0
    private var wantsFirstFocus = false
    private var preferredFirstFocusView: UIView?
    private var focusAttempts = 0
    private var lastLayoutWidth: CGFloat = -1
    private var lastInset: CGFloat = -1
    private var lastTrailingInset: CGFloat = -1
    private var lastItemHeight: CGFloat = -1
    private var lastKind: TVHomeShelfKind = .poster

    private var kind: TVHomeShelfKind = .poster
    private var detailText: (BaseItemDto) -> String = { _ in "" }
    private var showsSeeAll = false
    private var itemHeight: CGFloat = TVHomeShelfMetrics.posterHeight
    private var horizontalInset: CGFloat = 0
    private var trailingInset: CGFloat = 0
    private var isFocusEnabled = true
    private var client: JellyfinClient?
    private var displayScale: CGFloat = 1
    private var onFocus: (BaseItemDto?) -> Void = { _ in }
    private var onSelect: (BaseItemDto) -> Void = { _ in }
    private var onSeeAll: () -> Void = {}
    private weak var rowFocus: HomeRowsFocusCoordinator?
    private var rowIndex = 0
    private var focusItemGeneration = 0

    var itemCount: Int { entries.count }

    private var itemWidth: CGFloat {
        switch kind {
        case .poster: TVHomeShelfMetrics.posterWidth
        case .landscape: TVHomeShelfMetrics.landscapeWidth
        }
    }

    override var preferredFocusEnvironments: [UIFocusEnvironment] {
        if let preferredFirstFocusView {
            return [preferredFirstFocusView]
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
        // Let the focus engine pick the nearest card when focus enters a row.
        collectionView.remembersLastFocusedIndexPath = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(TVHomePosterCell.self, forCellWithReuseIdentifier: TVHomePosterCell.reuseIdentifier)
        collectionView.register(TVHomeLandscapeCell.self, forCellWithReuseIdentifier: TVHomeLandscapeCell.reuseIdentifier)
        collectionView.register(TVHomeSeeAllCell.self, forCellWithReuseIdentifier: TVHomeSeeAllCell.reuseIdentifier)

        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        self.collectionView = collectionView
        collectionView.isUserInteractionEnabled = isFocusEnabled

        dataSource = UICollectionViewDiffableDataSource<Section, ItemID>(collectionView: collectionView) { [weak self] collectionView, indexPath, identifier in
            guard let self, let entry = self.entriesByID[identifier] else { return nil }
            if identifier == .seeAll {
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: TVHomeSeeAllCell.reuseIdentifier,
                    for: indexPath
                ) as! TVHomeSeeAllCell
                cell.configure(isFocusEnabled: self.isFocusEnabled) { [weak self] in
                    self?.select(identifier)
                }
                return cell
            }
            guard let item = entry.item else { return nil }
            if self.kind == .landscape {
                let cell = collectionView.dequeueReusableCell(
                    withReuseIdentifier: TVHomeLandscapeCell.reuseIdentifier,
                    for: indexPath
                ) as! TVHomeLandscapeCell
                cell.configure(
                    item: item,
                    client: self.client,
                    displayScale: self.displayScale,
                    isFocusEnabled: self.isFocusEnabled,
                    onFocus: { [weak self] in self?.onFocus(item) },
                    onSelect: { [weak self] in self?.select(identifier) }
                )
                return cell
            }
            let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: TVHomePosterCell.reuseIdentifier,
                for: indexPath
            ) as! TVHomePosterCell
            cell.configure(
                item: item,
                subtitle: self.detailText(item),
                client: self.client,
                displayScale: self.displayScale,
                isFocusEnabled: self.isFocusEnabled,
                onFocus: { [weak self] in self?.onFocus(item) },
                onSelect: { [weak self] in self?.select(identifier) }
            )
            return cell
        }
        applyEntries()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard abs(collectionView.bounds.width - lastLayoutWidth) > 0.5 else { return }
        lastLayoutWidth = collectionView.bounds.width
        collectionView.collectionViewLayout.invalidateLayout()
    }

    func update(
        items: [BaseItemDto],
        kind: TVHomeShelfKind,
        detailText: @escaping (BaseItemDto) -> String,
        showsSeeAll: Bool,
        itemHeight: CGFloat,
        horizontalInset: CGFloat,
        trailingInset: CGFloat,
        focusRequest: Int,
        isFocusEnabled: Bool,
        rowFocus: HomeRowsFocusCoordinator?,
        rowIndex: Int,
        client: JellyfinClient?,
        displayScale: CGFloat,
        onFocus: @escaping (BaseItemDto?) -> Void,
        onSelect: @escaping (BaseItemDto) -> Void,
        onSeeAll: @escaping () -> Void
    ) {
        let layoutChanged = abs(lastItemHeight - itemHeight) > 0.5
            || abs(lastInset - horizontalInset) > 0.5
            || abs(lastTrailingInset - trailingInset) > 0.5
            || lastKind != kind
        lastItemHeight = itemHeight
        lastInset = horizontalInset
        lastTrailingInset = trailingInset
        lastKind = kind

        let previousEntries = entries
        let previousShowsSeeAll = self.showsSeeAll
        let previousDisplayScale = displayScale

        self.kind = kind
        self.detailText = detailText
        self.showsSeeAll = showsSeeAll
        self.itemHeight = itemHeight
        self.horizontalInset = horizontalInset
        self.trailingInset = trailingInset
        self.isFocusEnabled = isFocusEnabled
        self.client = client
        self.displayScale = displayScale
        self.onFocus = onFocus
        self.onSelect = onSelect
        self.onSeeAll = onSeeAll
        self.rowFocus = rowFocus
        self.rowIndex = rowIndex
        rowFocus?.register(index: rowIndex, controller: self)

        entries = makeEntries(items: items, showsSeeAll: showsSeeAll)
        entriesByID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        let needsReload = previousEntries != entries
            || previousShowsSeeAll != showsSeeAll
            || previousDisplayScale != displayScale

        guard isViewLoaded else { return }
        collectionView.isUserInteractionEnabled = isFocusEnabled
        applyFocusEnabledToVisibleCells()
        if !isFocusEnabled {
            wantsFirstFocus = false
            preferredFirstFocusView = nil
            focusAttempts = 0
        }
        if layoutChanged {
            collectionView.collectionViewLayout.invalidateLayout()
        }
        if needsReload {
            applyEntries()
        }

        if focusRequest != lastFocusRequest {
            lastFocusRequest = focusRequest
            if focusRequest > 0 {
                wantsFirstFocus = true
                focusAttempts = 0
                DispatchQueue.main.async { [weak self] in
                    self?.focusFirstItem()
                }
            }
        } else if isFocusEnabled && wantsFirstFocus {
            DispatchQueue.main.async { [weak self] in
                self?.focusFirstItem()
            }
        }
    }

    func unregisterRow() {
        rowFocus?.unregister(index: rowIndex, controller: self)
    }

    func nearestItemIndex(forWindowMidX x: CGFloat) -> Int {
        guard !entries.isEmpty, isViewLoaded else { return 0 }
        let frame = collectionView.convert(collectionView.bounds, to: nil)
        return HomeRowMoveLogic.nearestItemIndex(
            windowMidX: x,
            targetFrameMinX: frame.minX,
            contentOffsetX: collectionView.contentOffset.x,
            horizontalInset: horizontalInset,
            itemWidth: itemWidth,
            spacing: PelagicaTheme.cardSpacing,
            itemCount: entries.count
        )
    }

    func focusItem(at index: Int) {
        focusItemGeneration += 1
        focusItem(at: index, attempt: 0, generation: focusItemGeneration)
    }

    private func focusItem(at index: Int, attempt: Int, generation: Int) {
        guard isViewLoaded, entries.indices.contains(index), focusItemGeneration == generation else { return }
        collectionView.layoutIfNeeded()
        let target = IndexPath(item: index, section: 0)
        collectionView.scrollToItem(at: target, at: .centeredHorizontally, animated: false)
        collectionView.layoutIfNeeded()
        guard let cell = collectionView.cellForItem(at: target) as? TVHomeShelfCell,
              let focusSystem = UIFocusSystem.focusSystem(for: cell.focusView)
        else {
            retryFocusItem(at: index, attempt: attempt, generation: generation)
            return
        }
        preferredFirstFocusView = cell.focusView
        focusSystem.requestFocusUpdate(to: cell.focusView)
        focusSystem.updateFocusIfNeeded()
        if let focused = focusSystem.focusedItem,
           focused === cell.focusView || (focused as? UIView)?.isDescendant(of: cell.focusView) == true {
            return
        }
        retryFocusItem(at: index, attempt: attempt, generation: generation)
    }

    private func retryFocusItem(at index: Int, attempt: Int, generation: Int) {
        guard attempt < 20 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            self?.focusItem(at: index, attempt: attempt + 1, generation: generation)
        }
    }

    func focusFirstItem() {
        guard wantsFirstFocus, isFocusEnabled, !entries.isEmpty else { return }
        collectionView.layoutIfNeeded()
        let target = IndexPath(item: 0, section: 0)
        guard let cell = collectionView.cellForItem(at: target) as? TVHomeShelfCell,
              let focusSystem = UIFocusSystem.focusSystem(for: cell.focusView)
        else {
            focusAttempts += 1
            if focusAttempts <= 5 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                    self?.focusFirstItem()
                }
            } else {
                wantsFirstFocus = false
            }
            return
        }
        preferredFirstFocusView = cell.focusView
        wantsFirstFocus = false
        focusSystem.requestFocusUpdate(to: cell.focusView)
    }

    private func makeEntries(items: [BaseItemDto], showsSeeAll: Bool) -> [Entry] {
        var seen = Set<ItemID>()
        var result: [Entry] = []
        for (index, item) in items.enumerated() {
            let base = item.id ?? "item-\(index)-\(item.name ?? "")"
            var id = ItemID.item(base)
            if seen.contains(id) {
                id = .item("\(base)-\(index)")
            }
            seen.insert(id)
            result.append(Entry(id: id, item: item))
        }
        if showsSeeAll, !seen.contains(.seeAll) {
            result.append(Entry(id: .seeAll, item: nil))
        }
        return result
    }

    private func applyEntries() {
        guard dataSource != nil else { return }
        let newIDs = entries.map(\.id)
        if newIDs == currentIDs {
            var snapshot = dataSource.snapshot()
            guard !snapshot.itemIdentifiers.isEmpty else { return }
            snapshot.reconfigureItems(snapshot.itemIdentifiers)
            dataSource.apply(snapshot, animatingDifferences: false)
            return
        }
        currentIDs = newIDs
        var snapshot = NSDiffableDataSourceSnapshot<Section, ItemID>()
        snapshot.appendSections([.main])
        snapshot.appendItems(newIDs, toSection: .main)
        dataSource.apply(snapshot, animatingDifferences: false)
    }

    private func applyFocusEnabledToVisibleCells() {
        for cell in collectionView.visibleCells {
            (cell as? TVHomeShelfCell)?.applyFocusEnabled(isFocusEnabled)
        }
    }

    private func makeLayout() -> UICollectionViewLayout {
        UICollectionViewCompositionalLayout { [weak self] _, _ in
            guard let self else { return nil }
            let size = NSCollectionLayoutSize(
                widthDimension: .absolute(self.itemWidth),
                heightDimension: .absolute(self.itemHeight)
            )
            let item = NSCollectionLayoutItem(layoutSize: size)
            let group = NSCollectionLayoutGroup.horizontal(layoutSize: size, subitems: [item])
            let section = NSCollectionLayoutSection(group: group)
            section.orthogonalScrollingBehavior = .continuous
            section.interGroupSpacing = PelagicaTheme.cardSpacing
            section.contentInsetsReference = .none
            section.contentInsets = NSDirectionalEdgeInsets(
                top: TVHomeShelfMetrics.railVerticalPadding,
                leading: self.horizontalInset,
                bottom: TVHomeShelfMetrics.railVerticalPadding,
                trailing: self.trailingInset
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
        guard let entry = entriesByID[id] else { return }
        if id == .seeAll {
            onSeeAll()
        } else if let item = entry.item {
            onSelect(item)
        }
    }

    func collectionView(
        _ collectionView: UICollectionView,
        didUpdateFocusIn context: UICollectionViewFocusUpdateContext,
        with coordinator: UIFocusAnimationCoordinator
    ) {
        if context.nextFocusedIndexPath != nil {
            preferredFirstFocusView = nil
        }
        guard let indexPath = context.nextFocusedIndexPath,
              let id = dataSource.itemIdentifier(for: indexPath),
              let entry = entriesByID[id] else { return }
        if id == .seeAll {
            onFocus(nil)
        } else if let item = entry.item {
            onFocus(item)
        }
    }
}

class TVHomeShelfCell: UICollectionViewCell {
    var isFocusEnabled = true
    var focusView: UIView { self }

    override var canBecomeFocused: Bool { isFocusEnabled }

    func applyFocusEnabled(_ enabled: Bool) {
        isFocusEnabled = enabled
        isUserInteractionEnabled = enabled
    }
}

final class TVHomeCardView: PelagicaCardView {
    var isFocusEnabled = true

    override var canBecomeFocused: Bool { isFocusEnabled }
}

final class TVHomePosterCell: TVHomeShelfCell {
    static let reuseIdentifier = "TVHomePosterCell"

    private let cardView = TVHomeCardView()
    override var focusView: UIView { cardView }

    override func applyFocusEnabled(_ enabled: Bool) {
        super.applyFocusEnabled(enabled)
        cardView.isFocusEnabled = enabled
        cardView.isUserInteractionEnabled = enabled
    }
    private let posterImageView = UIImageView()
    private let fallbackImageView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let badgeView = UIImageView()
    private var imageTask: ImageTask?
    private var imageURLString: String?
    private var onSelect: (() -> Void)?
    private var onFocus: (() -> Void)?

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
            width: TVHomeShelfMetrics.posterWidth,
            height: TVHomeShelfMetrics.posterHeight
        )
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

        fallbackImageView.translatesAutoresizingMaskIntoConstraints = false
        fallbackImageView.image = UIImage(systemName: "film")
        fallbackImageView.tintColor = UIColor.white.withAlphaComponent(0.3)
        fallbackImageView.contentMode = .scaleAspectFit
        fallbackImageView.isHidden = true
        cardView.contentView.addSubview(fallbackImageView)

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
            cardView.widthAnchor.constraint(equalToConstant: TVHomeShelfMetrics.posterWidth),
            cardView.heightAnchor.constraint(equalToConstant: TVHomeShelfMetrics.posterHeight),

            posterImageView.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            posterImageView.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            posterImageView.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            posterImageView.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),

            fallbackImageView.centerXAnchor.constraint(equalTo: posterImageView.centerXAnchor),
            fallbackImageView.centerYAnchor.constraint(equalTo: posterImageView.centerYAnchor),
            fallbackImageView.widthAnchor.constraint(equalToConstant: 48),
            fallbackImageView.heightAnchor.constraint(equalToConstant: 48),

            labels.topAnchor.constraint(equalTo: cardView.bottomAnchor, constant: PelagicaTheme.cardCaptionSpacing),
            labels.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            labels.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),

            badgeView.topAnchor.constraint(equalTo: posterImageView.topAnchor, constant: PelagicaTheme.watchedBadgeInset),
            badgeView.trailingAnchor.constraint(equalTo: posterImageView.trailingAnchor, constant: -PelagicaTheme.watchedBadgeInset),
            badgeView.widthAnchor.constraint(equalToConstant: PelagicaTheme.watchedBadgeSize),
            badgeView.heightAnchor.constraint(equalToConstant: PelagicaTheme.watchedBadgeSize),
        ])
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView.map { $0 === self || $0.isDescendant(of: self) } ?? false
        cardView.setFocusRing(focused, coordinator: coordinator)
        if focused {
            onFocus?()
        }
    }

    func configure(
        item: BaseItemDto,
        subtitle: String,
        client: JellyfinClient?,
        displayScale: CGFloat,
        isFocusEnabled: Bool,
        onFocus: @escaping () -> Void,
        onSelect: @escaping () -> Void
    ) {
        self.onFocus = onFocus
        self.onSelect = onSelect
        applyFocusEnabled(isFocusEnabled)
        cardView.isFocusEnabled = isFocusEnabled
        cardView.isUserInteractionEnabled = isFocusEnabled

        let hidesLabels = CardLabels.areHidden(inShowcase: false, item: item)
        titleLabel.text = item.name ?? Strings.Common.noTitle
        subtitleLabel.text = subtitle
        titleLabel.isHidden = hidesLabels
        subtitleLabel.isHidden = hidesLabels
        badgeView.isHidden = item.userData?.isPlayed != true

        let url = imageURL(item: item, client: client, displayScale: displayScale)
        let urlString = url?.absoluteString
        guard urlString != imageURLString else { return }
        imageURLString = urlString
        imageTask?.cancel()
        imageTask = nil
        posterImageView.image = nil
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
                self.posterImageView.image = image
                self.fallbackImageView.isHidden = true
            } else {
                self.fallbackImageView.isHidden = false
            }
        }
    }

    private func imageURL(item: BaseItemDto, client: JellyfinClient?, displayScale: CGFloat) -> URL? {
        guard let client else { return nil }
        return ArtworkURL.card(
            for: item,
            client: client,
            pixelWidth: Int((TVHomeShelfMetrics.posterWidth * displayScale).rounded()),
            pixelHeight: Int((TVHomeShelfMetrics.posterHeight * displayScale).rounded())
        )
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageTask?.cancel()
        imageTask = nil
        imageURLString = nil
        posterImageView.image = nil
        fallbackImageView.isHidden = true
        titleLabel.text = nil
        subtitleLabel.text = nil
        badgeView.isHidden = true
        cardView.setFocusRing(false)
        onSelect = nil
        onFocus = nil
    }

    @objc private func handleSelect() {
        onSelect?()
    }
}

final class TVHomeLandscapeCell: TVHomeShelfCell {
    static let reuseIdentifier = "TVHomeLandscapeCell"

    private let cardView = TVHomeCardView()
    override var focusView: UIView { cardView }

    override func applyFocusEnabled(_ enabled: Bool) {
        super.applyFocusEnabled(enabled)
        cardView.isFocusEnabled = enabled
        cardView.isUserInteractionEnabled = enabled
    }
    private let artworkView = UIView()
    private let imageView = UIImageView()
    private let fallbackImageView = UIImageView()
    private let progressTrack = UIView()
    private let progressFill = UIView()
    private let badgeView = UIImageView()
    private var progressFillWidth: NSLayoutConstraint!
    private var imageTask: ImageTask?
    private var imageURLString: String?
    private var onSelect: (() -> Void)?
    private var onFocus: (() -> Void)?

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
            width: TVHomeShelfMetrics.landscapeWidth,
            height: TVHomeShelfMetrics.landscapeHeight
        )
        cardView.contentViewInsets = .zero
        cardView.focusSizeIncrease = NSDirectionalEdgeInsets(top: -8, leading: -8, bottom: -8, trailing: -8)
        cardView.clipsToBounds = false
        cardView.contentView.clipsToBounds = false
        cardView.addTarget(self, action: #selector(handleSelect), for: .primaryActionTriggered)
        contentView.addSubview(cardView)
        cardView.installFocusRing(cornerRadius: PelagicaTheme.landscapeCornerRadius)

        artworkView.translatesAutoresizingMaskIntoConstraints = false
        artworkView.clipsToBounds = true
        artworkView.layer.cornerRadius = PelagicaTheme.landscapeCornerRadius
        artworkView.layer.cornerCurve = .continuous
        artworkView.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        cardView.contentView.addSubview(artworkView)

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

        progressTrack.translatesAutoresizingMaskIntoConstraints = false
        progressTrack.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        progressTrack.layer.zPosition = 2
        progressTrack.isHidden = true
        artworkView.addSubview(progressTrack)

        progressFill.translatesAutoresizingMaskIntoConstraints = false
        progressFill.backgroundColor = .white
        progressTrack.addSubview(progressFill)

        badgeView.translatesAutoresizingMaskIntoConstraints = false
        badgeView.image = UIImage(systemName: "checkmark.circle.fill")
        badgeView.tintColor = UIColor(red: 0.19, green: 0.78, blue: 0.35, alpha: 1)
        badgeView.contentMode = .scaleAspectFit
        artworkView.addSubview(badgeView)

        progressFillWidth = progressFill.widthAnchor.constraint(equalToConstant: 0)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.widthAnchor.constraint(equalToConstant: TVHomeShelfMetrics.landscapeWidth),
            cardView.heightAnchor.constraint(equalToConstant: TVHomeShelfMetrics.landscapeHeight),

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
            fallbackImageView.widthAnchor.constraint(equalToConstant: 44),
            fallbackImageView.heightAnchor.constraint(equalToConstant: 44),

            progressTrack.leadingAnchor.constraint(equalTo: artworkView.leadingAnchor),
            progressTrack.trailingAnchor.constraint(equalTo: artworkView.trailingAnchor),
            progressTrack.bottomAnchor.constraint(equalTo: artworkView.bottomAnchor),
            progressTrack.heightAnchor.constraint(equalToConstant: 6),

            progressFill.leadingAnchor.constraint(equalTo: progressTrack.leadingAnchor),
            progressFill.topAnchor.constraint(equalTo: progressTrack.topAnchor),
            progressFill.bottomAnchor.constraint(equalTo: progressTrack.bottomAnchor),
            progressFillWidth,

            badgeView.topAnchor.constraint(equalTo: artworkView.topAnchor, constant: PelagicaTheme.watchedBadgeInset),
            badgeView.trailingAnchor.constraint(equalTo: artworkView.trailingAnchor, constant: -PelagicaTheme.watchedBadgeInset),
            badgeView.widthAnchor.constraint(equalToConstant: PelagicaTheme.watchedBadgeSize),
            badgeView.heightAnchor.constraint(equalToConstant: PelagicaTheme.watchedBadgeSize),
        ])
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView.map { $0 === self || $0.isDescendant(of: self) } ?? false
        cardView.setFocusRing(focused, coordinator: coordinator)
        if focused {
            onFocus?()
        }
    }

    func configure(
        item: BaseItemDto,
        client: JellyfinClient?,
        displayScale: CGFloat,
        isFocusEnabled: Bool,
        onFocus: @escaping () -> Void,
        onSelect: @escaping () -> Void
    ) {
        self.onFocus = onFocus
        self.onSelect = onSelect
        applyFocusEnabled(isFocusEnabled)
        cardView.isFocusEnabled = isFocusEnabled
        cardView.isUserInteractionEnabled = isFocusEnabled

        let progress = progress(for: item)
        progressTrack.isHidden = progress == nil
        progressFillWidth.constant = TVHomeShelfMetrics.landscapeWidth * (progress ?? 0)
        badgeView.isHidden = item.userData?.isPlayed != true

        let url = imageURL(item: item, client: client, displayScale: displayScale)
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

    private func progress(for item: BaseItemDto) -> CGFloat? {
        guard
            let runtime = item.runTimeTicks, runtime > 0,
            let position = item.userData?.playbackPositionTicks
        else { return nil }
        return min(max(CGFloat(position) / CGFloat(runtime), 0), 1)
    }

    private func imageURL(item: BaseItemDto, client: JellyfinClient?, displayScale: CGFloat) -> URL? {
        guard let client else { return nil }
        let pixelWidth = Int((TVHomeShelfMetrics.landscapeWidth * displayScale).rounded())
        let pixelHeight = Int((TVHomeShelfMetrics.landscapeHeight * displayScale).rounded())
        return ItemImages.url(
            ItemImages.backdropLandscape(item),
            client: client,
            width: pixelWidth,
            height: pixelHeight
        )
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageTask?.cancel()
        imageTask = nil
        imageURLString = nil
        imageView.image = nil
        fallbackImageView.isHidden = true
        progressTrack.isHidden = true
        progressFillWidth.constant = 0
        badgeView.isHidden = true
        cardView.setFocusRing(false)
        onSelect = nil
        onFocus = nil
    }

    @objc private func handleSelect() {
        onSelect?()
    }
}

final class TVHomeSeeAllCell: TVHomeShelfCell {
    static let reuseIdentifier = "TVHomeSeeAllCell"

    private let cardView = TVHomeCardView()
    override var focusView: UIView { cardView }

    override func applyFocusEnabled(_ enabled: Bool) {
        super.applyFocusEnabled(enabled)
        cardView.isFocusEnabled = enabled
        cardView.isUserInteractionEnabled = enabled
    }
    private let placeholderView = UIView()
    private let chevronView = UIImageView()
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
            width: TVHomeShelfMetrics.posterWidth,
            height: TVHomeShelfMetrics.posterHeight
        )
        cardView.contentViewInsets = .zero
        cardView.focusSizeIncrease = NSDirectionalEdgeInsets(top: -8, leading: -8, bottom: -8, trailing: -8)
        cardView.clipsToBounds = false
        cardView.contentView.clipsToBounds = false
        cardView.addTarget(self, action: #selector(handleSelect), for: .primaryActionTriggered)
        contentView.addSubview(cardView)
        cardView.installFocusRing(cornerRadius: PelagicaTheme.cardCornerRadius)

        placeholderView.translatesAutoresizingMaskIntoConstraints = false
        placeholderView.backgroundColor = UIColor.white.withAlphaComponent(0.06)
        placeholderView.layer.cornerRadius = PelagicaTheme.cardCornerRadius
        placeholderView.layer.cornerCurve = .continuous
        cardView.contentView.addSubview(placeholderView)

        chevronView.translatesAutoresizingMaskIntoConstraints = false
        chevronView.image = UIImage(systemName: "chevron.right.2")
        chevronView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 56, weight: .semibold)
        chevronView.tintColor = .white
        chevronView.contentMode = .scaleAspectFit
        placeholderView.addSubview(chevronView)

        NSLayoutConstraint.activate([
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.widthAnchor.constraint(equalToConstant: TVHomeShelfMetrics.posterWidth),
            cardView.heightAnchor.constraint(equalToConstant: TVHomeShelfMetrics.posterHeight),

            placeholderView.topAnchor.constraint(equalTo: cardView.contentView.topAnchor),
            placeholderView.leadingAnchor.constraint(equalTo: cardView.contentView.leadingAnchor),
            placeholderView.trailingAnchor.constraint(equalTo: cardView.contentView.trailingAnchor),
            placeholderView.bottomAnchor.constraint(equalTo: cardView.contentView.bottomAnchor),

            chevronView.centerXAnchor.constraint(equalTo: placeholderView.centerXAnchor),
            chevronView.centerYAnchor.constraint(equalTo: placeholderView.centerYAnchor),
        ])
    }

    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        let focused = context.nextFocusedView.map { $0 === self || $0.isDescendant(of: self) } ?? false
        cardView.setFocusRing(focused, coordinator: coordinator)
    }

    func configure(isFocusEnabled: Bool, onSelect: @escaping () -> Void) {
        self.onSelect = onSelect
        applyFocusEnabled(isFocusEnabled)
        cardView.isFocusEnabled = isFocusEnabled
        cardView.isUserInteractionEnabled = isFocusEnabled
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cardView.setFocusRing(false)
        onSelect = nil
    }

    @objc private func handleSelect() {
        onSelect?()
    }
}

final class HomeRowsFocusCoordinator: ObservableObject {
    private struct WeakRow {
        weak var controller: TVHomeShelfViewController?
    }

    private var rows: [Int: WeakRow] = [:]
    var onWillFocusRow: ((Int) -> Void)?
    var activeRowIndex = 0

    func register(index: Int, controller: TVHomeShelfViewController) {
        rows[index] = WeakRow(controller: controller)
    }

    func unregister(index: Int, controller: TVHomeShelfViewController) {
        guard rows[index]?.controller === controller else { return }
        rows.removeValue(forKey: index)
    }

    /// Returns true when this move is handled here. The top row's Up is left
    /// to the Home focus stage, which returns focus to the hero.
    func move(from index: Int, heading: UIFocusHeading, sourceMidX: CGFloat?) -> Bool {
        let direction: HomeFocusDirection = heading.contains(.up) ? .up : .down
        switch HomeRowMoveLogic.decision(from: index, direction: direction, rowCount: rows.count) {
        case .handoffToStage:
            return false
        case .block:
            return true
        case .move(let targetIndex):
            guard let target = rows[targetIndex]?.controller, target.itemCount > 0 else {
                return true
            }
            let itemIndex = target.nearestItemIndex(forWindowMidX: sourceMidX ?? 0)
            onWillFocusRow?(targetIndex)
            DispatchQueue.main.async {
                target.focusItem(at: itemIndex)
            }
            return true
        }
    }
}
