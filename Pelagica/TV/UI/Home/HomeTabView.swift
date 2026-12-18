//
//  HomeTabView.swift
//  Pelagica
//
//  Two modes. The carousel hero holds the screen until focus moves
//  into the rows, then the page becomes the showcase: the focused card's art and
//  details, with the rows pinned below them.
//

import JellyfinAPI
import SwiftUI
import UIKit

struct HomeTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var navigationCoordinator: TabNavigationCoordinator

    @StateObject private var model = HomeModel()
    @StateObject private var rowFocus = HomeRowsFocusCoordinator()
    @State private var isShowcase = false
    @State private var showcaseItem: BaseItemDto?
    @State private var showcaseRowTop: CGFloat?
    @State private var activeRowIndex = 0
    @State private var focusPlayToken = 0
    @State private var showcaseFocusWork: Task<Void, Never>?
    /// Leading safe-area inset of the page, so the hero copy aligns with the rows.
    @State private var safeLeading: CGFloat = 0
    @Environment(\.displayScale) private var displayScale
    /// Down from the top bar: hand focus to the hero action row.
    var heroFocusToken = 0
    /// True while the top bar owns focus, so rows cannot take focus directly from it.
    var isTopBarFocused = false
    /// Reports when the rows own the screen, so the top bar can step out of their way.
    var onShowcaseChange: (Bool) -> Void = { _ in }

    var body: some View {
        NavigationStack(path: $navigationCoordinator.homePath) {
            ZStack(alignment: .topLeading) {
                PelagicaBackground()

                if model.isLoadingConfig {
                    ProgressView()
                        .tint(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.mediaBarItems.isEmpty {
                    ScrollView {
                        ShowcaseRowsView(rows: rows, isShowcase: false, leadingInset: safeLeading)
                            .padding(.top, 120)
                            .padding(.bottom, 60)
                    }
                } else {
                    HomeFocusStage(
                        isRowsActive: isShowcase,
                        hero: AnyView(
                            HeroCarouselView(
                                items: model.mediaBarItems,
                                showFavoriteButton: model.mediaBarShowFavoriteButton,
                                focusPlayToken: focusPlayToken,
                                isActive: !isShowcase,
                                leadingInset: safeLeading
                            )
                            .environmentObject(appState)
                            .environmentObject(navigationCoordinator)
                        ),
                        showcase: AnyView(
                            Group {
                                if isShowcase, let showcaseItem {
                                    ShowcaseHeroView(item: showcaseItem, rowTop: showcaseRowTop, leadingInset: safeLeading)
                                }
                            }
                            .environmentObject(appState)
                        ),
                        rows: AnyView(
                            ShowcaseRowsView(
                                rows: rows,
                                isShowcase: isShowcase,
                                isRowFocusEnabled: true,
                                rowFocus: rowFocus,
                                onItemFocused: { item in
                                    if isShowcase {
                                        focusShowcaseItem(item)
                                    } else {
                                        enterShowcase(with: item)
                                    }
                                },
                                onRowTopChanged: { top in showcaseRowTop = top },
                                onActiveRowChanged: { activeRowIndex = $0 },
                                leadingInset: safeLeading
                            )
                            .environmentObject(appState)
                            .environmentObject(navigationCoordinator)
                            .environment(\.displayScale, displayScale)
                        ),
                        canEnterRows: { !rows.isEmpty },
                        canExitRows: { rowFocus.activeRowIndex == 0 },
                        onShowcaseChange: { setShowcase($0) }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                }

                if model.serverUnreachable {
                    Text("The server is not answering. Some rows are missing.")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.leading, PelagicaTheme.screenInset)
                        .padding(.top, PelagicaTheme.topBarContentInset)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { safeLeading = $0 }
            .navigationDestination(for: HomeSeeAllRoute.self) { route in
                HomeSeeAllView(route: route)
            }
            .pelagicaDestinations()
        }
        .onDisappear {
            showcaseFocusWork?.cancel()
            showcaseFocusWork = nil
            navigationCoordinator.homePath = NavigationPath()
        }
        .task {
            model.bind(appState: appState)
            await model.loadHome()
        }
        .onChange(of: appState.watchStateVersion) {
            Task { await model.refreshProgressRows() }
        }
        .onChange(of: appState.mirror.revision) {
            Task { await model.mirrorDidUpdate() }
        }
        .onChange(of: heroFocusToken) { _, _ in
            if isShowcase {
                exitShowcase()
            } else {
                focusPlayToken += 1
            }
        }
        .onChange(of: isShowcase) { _, active in
            onShowcaseChange(active)
        }
    }

    private var rows: [HomeRow] {
        model.slots.flatMap(\.rows).filter { !$0.isEmpty }
    }

    private func setShowcase(_ active: Bool) {
        guard isShowcase != active else { return }
        if !active {
            showcaseFocusWork?.cancel()
            showcaseFocusWork = nil
        }
        withAnimation(.easeInOut(duration: 0.25)) {
            isShowcase = active
        }
    }

    private func enterShowcase(with item: BaseItemDto? = nil) {
        guard !isShowcase, let target = item ?? rows.first?.items.first else { return }
        focusShowcaseItem(target, immediate: true)
        setShowcase(true)
    }

    private func exitShowcase() {
        guard isShowcase else { return }
        setShowcase(false)
        focusPlayToken += 1
    }

    /// Focus changes settle before the showcase swaps its artwork and copy.
    private func focusShowcaseItem(_ item: BaseItemDto, immediate: Bool = false) {
        guard immediate || showcaseItem?.id != item.id else { return }
        showcaseFocusWork?.cancel()
        showcaseFocusWork = nil
        if immediate || showcaseItem == nil {
            showcaseItem = item
            return
        }
        showcaseFocusWork = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            showcaseItem = item
        }
    }
}

#Preview {
    HomeTabView()
        .environmentObject(AppState())
        .environmentObject(TabNavigationCoordinator())
}

struct HomeFocusStage: UIViewControllerRepresentable {
    let isRowsActive: Bool
    let hero: AnyView
    let showcase: AnyView
    let rows: AnyView
    let canEnterRows: () -> Bool
    let canExitRows: () -> Bool
    let onShowcaseChange: (Bool) -> Void

    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller(
            rowsActive: isRowsActive,
            hero: hosted(hero),
            showcase: hosted(showcase),
            rows: hosted(rows)
        )
        controller.canEnterRows = canEnterRows
        controller.canExitRows = canExitRows
        controller.onShowcaseChange = onShowcaseChange
        return controller
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.canEnterRows = canEnterRows
        controller.canExitRows = canExitRows
        controller.onShowcaseChange = onShowcaseChange
        controller.updateContent(
            hero: hosted(hero),
            showcase: hosted(showcase),
            rows: hosted(rows)
        )
        if controller.rowsActive != isRowsActive {
            controller.setRowsActive(isRowsActive, focus: false, notify: false)
        }
    }

    private func hosted(_ content: AnyView) -> AnyView {
        AnyView(content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
    }

    @MainActor
    final class Controller: UIViewController, UIGestureRecognizerDelegate {
        let hero: UIHostingController<AnyView>
        let showcase: UIHostingController<AnyView>
        let rows: UIHostingController<AnyView>
        private(set) var rowsActive: Bool
        var canEnterRows: () -> Bool = { true }
        var canExitRows: () -> Bool = { true }
        var onShowcaseChange: (Bool) -> Void = { _ in }

        private weak var heroTarget: (any UIFocusItem)?
        private weak var rowTarget: (any UIFocusItem)?
        private var requestingFocus = false
        private let boundaryInput = BoundaryInputObserver()

        init(rowsActive: Bool, hero: AnyView, showcase: AnyView, rows: AnyView) {
            self.rowsActive = rowsActive
            self.hero = UIHostingController(rootView: Self.viewport(hero))
            self.showcase = UIHostingController(rootView: Self.viewport(showcase))
            self.rows = UIHostingController(rootView: Self.viewport(rows))
            super.init(nibName: nil, bundle: nil)
            for host in [self.hero, self.showcase, self.rows] {
                host.safeAreaRegions = []
            }
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        private static func viewport(_ content: AnyView) -> AnyView {
            AnyView(content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        }

        func updateContent(hero: AnyView, showcase: AnyView, rows: AnyView) {
            self.hero.rootView = Self.viewport(hero)
            self.showcase.rootView = Self.viewport(showcase)
            self.rows.rootView = Self.viewport(rows)
        }

        override func loadView() {
            view = UIView()
            view.backgroundColor = .clear
            for host in [showcase, hero, rows] {
                addChild(host)
                host.view.backgroundColor = .clear
                view.addSubview(host.view)
                host.didMove(toParent: self)
            }
            applyVisibility(animated: false)

            view.addGestureRecognizer(boundaryInput)
            let press = BoundaryPressRecognizer()
            press.onMove = { [weak self] heading in self?.beginBoundaryMove(heading) }
            view.addGestureRecognizer(press)
            for direction: UISwipeGestureRecognizer.Direction in [.up, .down] {
                let swipe = BoundarySwipeRecognizer(target: self, action: #selector(swiped(_:)))
                swipe.direction = direction
                swipe.allowedPressTypes = []
                swipe.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
                swipe.cancelsTouchesInView = false
                swipe.delaysTouchesBegan = false
                swipe.delaysTouchesEnded = false
                swipe.delegate = self
                view.addGestureRecognizer(swipe)
            }
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            for host in [hero, showcase, rows] {
                host.view.frame = view.bounds
            }
        }

        override var preferredFocusEnvironments: [UIFocusEnvironment] {
            if rowsActive {
                if let rowTarget, rowTarget.canBecomeFocused, rows.view.window != nil,
                   contains(rowTarget, in: rows) {
                    return [rowTarget]
                }
                return [rows]
            }
            if let heroTarget, heroTarget.canBecomeFocused, hero.view.window != nil,
               contains(heroTarget, in: hero) {
                return [heroTarget]
            }
            return [hero]
        }

        override func shouldUpdateFocus(in context: UIFocusUpdateContext) -> Bool {
            guard super.shouldUpdateFocus(in: context) else { return false }
            guard let heading = direction(for: context.focusHeading) else { return true }
            let state = boundaryState(blocked: boundaryInput.blocks(context.focusHeading) ? heading : nil)
            let decision = HomeFocusBoundaryLogic.decision(
                state: state,
                fromHero: contains(context.previouslyFocusedItem, in: hero),
                fromRows: contains(context.previouslyFocusedItem, in: rows),
                heading: heading,
                nextInHero: contains(context.nextFocusedItem, in: hero),
                nextInRows: contains(context.nextFocusedItem, in: rows)
            )
            switch decision {
            case .allow:
                return true
            case .block:
                return false
            case .handoff(let rowsActive):
                if rowsActive {
                    heroTarget = context.previouslyFocusedItem
                } else {
                    rowTarget = context.previouslyFocusedItem
                }
                scheduleHandoff(rowsActive: rowsActive)
                return false
            }
        }

        override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
            super.didUpdateFocus(in: context, with: coordinator)
            if contains(context.nextFocusedItem, in: hero) {
                heroTarget = context.nextFocusedItem
                if rowsActive { present(rowsActive: false, focus: false, notify: true) }
            } else if contains(context.nextFocusedItem, in: rows) {
                rowTarget = context.nextFocusedItem
                if !rowsActive { present(rowsActive: true, focus: false, notify: true) }
            } else if context.nextFocusedItem != nil {
                boundaryInput.invalidate()
            }
        }

        func setRowsActive(_ active: Bool, focus: Bool, notify: Bool) {
            present(rowsActive: active, focus: focus, notify: notify)
        }

        private func present(rowsActive: Bool, focus: Bool, notify: Bool) {
            let changed = self.rowsActive != rowsActive
            self.rowsActive = rowsActive
            applyVisibility(animated: changed)
            if notify { onShowcaseChange(rowsActive) }
            if focus {
                requestFocus(rowsActive: rowsActive, attempt: 0)
            }
        }

        private func requestFocus(rowsActive: Bool, attempt: Int) {
            guard view.window != nil else { return }
            view.layoutIfNeeded()
            guard let system = UIFocusSystem.focusSystem(for: view) else { return }
            system.requestFocusUpdate(to: self)
            system.updateFocusIfNeeded()
            if contains(system.focusedItem, in: rowsActive ? rows : hero) { return }
            guard attempt < 10 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                guard let self, self.rowsActive == rowsActive else { return }
                self.requestFocus(rowsActive: rowsActive, attempt: attempt + 1)
            }
        }

        private func applyVisibility(animated: Bool) {
            let visibility = HomeStageVisibility.forRowsActive(rowsActive)
            hero.view.isUserInteractionEnabled = visibility.heroInteractive
            hero.view.accessibilityElementsHidden = rowsActive
            showcase.view.isUserInteractionEnabled = false
            showcase.view.accessibilityElementsHidden = !rowsActive
            rows.view.isUserInteractionEnabled = visibility.rowsInteractive
            rows.view.accessibilityElementsHidden = !rowsActive
            let changes = {
                self.hero.view.alpha = visibility.heroAlpha
                self.showcase.view.alpha = visibility.showcaseAlpha
            }
            if animated && !UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.25, animations: changes)
            } else {
                changes()
            }
        }

        private func direction(for heading: UIFocusHeading) -> HomeFocusDirection? {
            if heading.contains(.up) { return .up }
            if heading.contains(.down) { return .down }
            if heading.contains(.left) { return .left }
            if heading.contains(.right) { return .right }
            return nil
        }

        private func boundaryState(blocked: HomeFocusDirection?) -> HomeFocusBoundaryState {
            HomeFocusBoundaryState(
                rowsActive: rowsActive,
                canEnterRows: canEnterRows(),
                canExitRows: canExitRows(),
                blockedDirection: blocked
            )
        }

        private func boundaryDestination(
            for heading: UIFocusHeading,
            from focused: (any UIFocusItem)?
        ) -> Bool? {
            guard let direction = direction(for: heading) else { return nil }
            return HomeFocusBoundaryLogic.boundaryHandoff(
                state: boundaryState(blocked: boundaryInput.blocks(heading) ? direction : nil),
                focusedInHero: contains(focused, in: hero),
                focusedInRows: contains(focused, in: rows),
                heading: direction
            )
        }

        private func beginBoundaryMove(_ heading: UIFocusHeading) {
            let focused = UIFocusSystem.focusSystem(for: view)?.focusedItem
            guard let target = boundaryDestination(for: heading, from: focused) else { return }
            if target { heroTarget = focused } else { rowTarget = focused }
            scheduleHandoff(rowsActive: target)
        }

        private func scheduleHandoff(rowsActive: Bool) {
            guard !requestingFocus else { return }
            requestingFocus = true
            boundaryInput.consumeBoundary(rowsActive ? .down : .up)
                            let cancellation = boundaryInput.cancellation
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard self.view.window != nil, self.boundaryInput.cancellation == cancellation else {
                    self.requestingFocus = false
                    return
                }
                let focused = UIFocusSystem.focusSystem(for: self.view)?.focusedItem
                guard self.contains(focused, in: rowsActive ? self.hero : self.rows) else {
                    self.requestingFocus = false
                    return
                }
                self.present(rowsActive: rowsActive, focus: true, notify: true)
                self.requestingFocus = false
            }

        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
            guard gestureRecognizer is BoundaryPressRecognizer,
                  press.type == .upArrow || press.type == .downArrow else { return false }
            let heading: UIFocusHeading = press.type == .upArrow ? .up : .down
            return boundaryDestination(
                for: heading,
                from: UIFocusSystem.focusSystem(for: view)?.focusedItem
            ) != nil
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let swipe = gestureRecognizer as? UISwipeGestureRecognizer else { return true }
            return boundaryDestination(
                for: swipe.direction == .up ? .up : .down,
                from: UIFocusSystem.focusSystem(for: view)?.focusedItem
            ) != nil
        }

        @objc private func swiped(_ recognizer: UISwipeGestureRecognizer) {
            guard recognizer.state == .ended else { return }
            beginBoundaryMove(recognizer.direction == .up ? .up : .down)
        }

        private func owningController(of item: any UIFocusEnvironment) -> UIViewController? {
            var environment: (any UIFocusEnvironment)? = item
            var seen = Set<ObjectIdentifier>()
            while let current = environment, seen.insert(ObjectIdentifier(current)).inserted {
                if let controller = current as? UIViewController { return controller }
                if let view = current as? UIView {
                    var responder: UIResponder? = view
                    while let current = responder {
                        if let controller = current as? UIViewController { return controller }
                        responder = current.next
                    }
                }
                environment = current.parentFocusEnvironment
            }
            return nil
        }

        private func contains(_ target: (any UIFocusItem)?, in host: UIViewController) -> Bool {
            guard let target else { return false }
            var controller = owningController(of: target)
            while let current = controller {
                if current === host { return true }
                controller = current.parent
            }
            return false
        }
    }

    /// Observes input without recognizing it. A boundary swipe owns only its
    /// vertical direction, including momentum after lift, until fresh input.
    final class BoundaryInputObserver: UIGestureRecognizer {
        private var isTouchInput = false
        private var consumedHeading: UIFocusHeading?
        private(set) var cancellation: UInt64 = 0

        init() {
            super.init(target: nil, action: nil)
            allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
            allowedPressTypes = [
                UIPress.PressType.upArrow, .downArrow, .leftArrow, .rightArrow, .select, .menu, .playPause
            ].map { NSNumber(value: $0.rawValue) }
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
        }

        func consumeBoundary(_ heading: UIFocusHeading) {
            if isTouchInput { consumedHeading = heading }
        }

        func blocks(_ heading: UIFocusHeading) -> Bool {
            consumedHeading.map { heading.contains($0) } ?? false
        }

        func invalidate() {
            isTouchInput = false
            consumedHeading = nil
            cancellation &+= 1
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            isTouchInput = true
            consumedHeading = nil
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {}
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            invalidate()
            state = .failed
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            isTouchInput = false
            consumedHeading = nil
            state = .failed
        }

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }

    private final class BoundarySwipeRecognizer: UISwipeGestureRecognizer {
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }

    private final class BoundaryPressRecognizer: UIGestureRecognizer {
        var onMove: ((UIFocusHeading) -> Void)?

        init() {
            super.init(target: nil, action: nil)
            allowedPressTypes = [UIPress.PressType.upArrow, .downArrow].map { NSNumber(value: $0.rawValue) }
            allowedTouchTypes = []
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent) {
            guard let press = presses.first else { state = .failed; return }
            state = .began
            onMove?(press.type == .upArrow ? .up : .down)
        }

        override func pressesChanged(_ presses: Set<UIPress>, with event: UIPressesEvent) {}
        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent) { state = .ended }
        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent) { state = .cancelled }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }
}
