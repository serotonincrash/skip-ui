// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
import SwiftUI
import XCTest

#if SKIP
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
#endif

/// A TabView keeps visited tabs alive like iOS, while appearance callbacks still follow tab switches.
final class TabRetentionTests: SkipUITestCase {
    // SKIP INSERT: @get:org.junit.Rule val composeRule = createAndroidComposeRule<ComponentActivity>()

    func testSwitchingBackToATabDoesNotRebuildIt() throws {
        #if !SKIP
        throw XCTSkip("Android composition behavior")
        #else
        let selection = State(initialValue: 0)
        let log = TabRetentionLog()
        composeRule.setContent {
            TabRetentionHost(selection: selection, log: log).Compose()
        }
        composeRule.waitForIdle()
        XCTAssertEqual(log.count("body 0"), 1)

        selection.wrappedValue = 1
        composeRule.waitForIdle()
        selection.wrappedValue = 0
        composeRule.waitForIdle()

        XCTAssertEqual(log.count("body 0"), 1, "returning to tab 0 rebuilt it: \(log.events)")
        XCTAssertEqual(log.count("body 1"), 1, "\(log.events)")
        #endif
    }

    func testAppearanceCallbacksFollowTabSwitches() throws {
        #if !SKIP
        throw XCTSkip("Android composition behavior")
        #else
        let selection = State(initialValue: 0)
        let log = TabRetentionLog()
        composeRule.setContent {
            TabRetentionHost(selection: selection, log: log).Compose()
        }
        composeRule.waitForIdle()
        XCTAssertEqual(log.events.filter { !$0.hasPrefix("body") }, ["appear 0", "task 0"])

        selection.wrappedValue = 1
        composeRule.waitForIdle()
        selection.wrappedValue = 0
        composeRule.waitForIdle()

        // Like iOS: leaving a tab disappears it and cancels its task; returning appears it and restarts the task.
        // (SwiftUI does not order a task's cancellation relative to onDisappear, so neither do we.)
        let lifecycle = log.events.filter { !$0.hasPrefix("body") }
        for (event, expected) in [("appear 0", 2), ("task 0", 2), ("disappear 0", 1), ("cancel 0", 1), ("appear 1", 1), ("task 1", 1), ("disappear 1", 1), ("cancel 1", 1)] {
            XCTAssertEqual(log.count(event), expected, "\(event): \(lifecycle)")
        }
        let tabZero = lifecycle.filter { $0.hasSuffix(" 0") }
        XCTAssertEqual(Array(tabZero.suffix(2)), ["appear 0", "task 0"], "tab 0 should end appeared with its task running: \(lifecycle)")
        #endif
    }
}

final class TabRetentionLog {
    var events: [String] = []

    func count(_ event: String) -> Int {
        return events.filter { $0 == event }.count
    }
}

struct TabRetentionHost: View {
    let selection: State<Int>
    let log: TabRetentionLog

    var body: some View {
        TabView(selection: selection.projectedValue) {
            TabRetentionContent(index: 0, log: log)
                .tabItem { Text("Zero") }
                .tag(0)
            TabRetentionContent(index: 1, log: log)
                .tabItem { Text("One") }
                .tag(1)
        }
    }
}

struct TabRetentionContent: View {
    let index: Int
    let log: TabRetentionLog

    var body: some View {
        let _ = log.events.append("body \(index)")
        Text("Tab \(index)")
            .onAppear { log.events.append("appear \(index)") }
            .onDisappear { log.events.append("disappear \(index)") }
            .task {
                log.events.append("task \(index)")
                do {
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } catch {
                    log.events.append("cancel \(index)")
                }
            }
    }
}
