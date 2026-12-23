import SwiftUI
import Testing
@testable import Pelagica

@MainActor
struct TopBarNavigationTests {
    @Test func popCurrentPathOnlyPopsTheOpenTab() {
        let coordinator = TabNavigationCoordinator()
        coordinator.homePath.append("home")
        coordinator.settingsPath.append("settings")
        coordinator.selectedTab = .home

        #expect(coordinator.hasPushedPage)
        #expect(coordinator.popCurrentPath())
        #expect(coordinator.homePath.isEmpty)
        #expect(coordinator.settingsPath.count == 1)

        coordinator.selectedTab = .settings
        #expect(coordinator.hasPushedPage)
        #expect(coordinator.popCurrentPath())
        #expect(coordinator.settingsPath.isEmpty)
        #expect(!coordinator.popCurrentPath())
    }

    @Test func popToRootClearsTheSettingsStack() {
        let coordinator = TabNavigationCoordinator()
        coordinator.selectedTab = .settings
        coordinator.settingsPath.append("settings")

        coordinator.popToRoot(.settings)

        #expect(coordinator.settingsPath.isEmpty)
        #expect(!coordinator.hasPushedPage)
    }
}
