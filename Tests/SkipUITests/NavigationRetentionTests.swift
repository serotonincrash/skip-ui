// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
import SwiftUI
import XCTest

#if SKIP
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
#endif

/// A NavigationStack keeps the screens beneath its top alive like iOS, while appearance callbacks follow pushes and pops.
final class NavigationRetentionTests: SkipUITestCase {
    // SKIP INSERT: @get:org.junit.Rule val composeRule = createAndroidComposeRule<ComponentActivity>()

    func testPoppingBackToTheRootDoesNotRebuildIt() throws {
        #if !SKIP
        throw XCTSkip("Android composition behavior")
        #else
        let path = State(initialValue: [Int]())
        let log = NavigationRetentionLog()
        composeRule.setContent {
            NavigationRetentionHost(path: path, log: log).Compose()
        }
        composeRule.waitForIdle()
        XCTAssertEqual(log.count("body root"), 1)

        path.wrappedValue = [1]
        composeRule.waitForIdle()
        path.wrappedValue = []
        composeRule.waitForIdle()

        XCTAssertEqual(log.count("body root"), 1, "popping back rebuilt the root: \(log.events)")
        XCTAssertEqual(log.count("body 1"), 1, "\(log.events)")
        #endif
    }

    func testAppearanceCallbacksFollowPushAndPop() throws {
        #if !SKIP
        throw XCTSkip("Android composition behavior")
        #else
        let path = State(initialValue: [Int]())
        let log = NavigationRetentionLog()
        composeRule.setContent {
            NavigationRetentionHost(path: path, log: log).Compose()
        }
        composeRule.waitForIdle()

        path.wrappedValue = [1]
        composeRule.waitForIdle()
        path.wrappedValue = []
        composeRule.waitForIdle()

        // Like iOS: pushing disappears the root and cancels its task; popping appears it again and restarts the task;
        // the popped screen disappears and is disposed
        let lifecycle = log.events.filter { !$0.hasPrefix("body") }
        for (event, expected) in [("appear root", 2), ("task root", 2), ("disappear root", 1), ("cancel root", 1), ("appear 1", 1), ("task 1", 1), ("disappear 1", 1), ("cancel 1", 1)] {
            XCTAssertEqual(log.count(event), expected, "\(event): \(lifecycle)")
        }
        let root = lifecycle.filter { $0.hasSuffix(" root") }
        XCTAssertEqual(Array(root.suffix(2)), ["appear root", "task root"], "the root should end appeared with its task running: \(lifecycle)")
        #endif
    }

    func testBackOnAnotherTabDoesNotPopAHiddenTabsStack() throws {
        #if !SKIP
        throw XCTSkip("Android composition behavior")
        #else
        let selection = State(initialValue: 0)
        let path = State(initialValue: [Int]())
        let log = NavigationRetentionLog()
        composeRule.setContent {
            NavigationRetentionTabsHost(selection: selection, path: path, log: log).Compose()
        }
        composeRule.waitForIdle()
        path.wrappedValue = [1]
        composeRule.waitForIdle()
        selection.wrappedValue = 1
        composeRule.waitForIdle()

        composeRule.runOnUiThread { composeRule.activity.onBackPressedDispatcher.onBackPressed() }
        composeRule.waitForIdle()

        XCTAssertEqual(path.wrappedValue, [1], "back on another tab popped the hidden tab's navigation stack")
        #endif
    }

    func testPushedScreenIsRetainedBeneathASecondPush() throws {
        #if !SKIP
        throw XCTSkip("Android composition behavior")
        #else
        let path = State(initialValue: [Int]())
        let log = NavigationRetentionLog()
        composeRule.setContent {
            NavigationRetentionHost(path: path, log: log).Compose()
        }
        composeRule.waitForIdle()

        path.wrappedValue = [1]
        composeRule.waitForIdle()
        path.wrappedValue = [1, 2]
        composeRule.waitForIdle()
        path.wrappedValue = [1]
        composeRule.waitForIdle()

        XCTAssertEqual(log.count("body 1"), 1, "popping back to a pushed screen rebuilt it: \(log.events)")
        XCTAssertEqual(log.count("body root"), 1, "\(log.events)")
        #endif
    }
}

struct NavigationRetentionTabsHost: View {
    let selection: State<Int>
    let path: State<[Int]>
    let log: NavigationRetentionLog

    var body: some View {
        TabView(selection: selection.projectedValue) {
            NavigationRetentionHost(path: path, log: log)
                .tabItem { Text("Stack") }
                .tag(0)
            Text("Other")
                .tabItem { Text("Other") }
                .tag(1)
        }
    }
}

final class NavigationRetentionLog {
    var events: [String] = []

    func count(_ event: String) -> Int {
        return events.filter { $0 == event }.count
    }
}

struct NavigationRetentionHost: View {
    let path: State<[Int]>
    let log: NavigationRetentionLog

    var body: some View {
        NavigationStack(path: path.projectedValue) {
            NavigationRetentionContent(name: "root", log: log)
                .navigationDestination(for: Int.self) { value in
                    NavigationRetentionContent(name: "\(value)", log: log)
                }
        }
    }
}

struct NavigationRetentionContent: View {
    let name: String
    let log: NavigationRetentionLog

    var body: some View {
        let _ = log.events.append("body \(name)")
        Text("Screen \(name)")
            .onAppear { log.events.append("appear \(name)") }
            .onDisappear { log.events.append("disappear \(name)") }
            .task {
                log.events.append("task \(name)")
                do {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } catch {
                    log.events.append("cancel \(name)")
                }
            }
    }
}
