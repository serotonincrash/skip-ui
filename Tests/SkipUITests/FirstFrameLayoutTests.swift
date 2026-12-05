// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
import SwiftUI
import XCTest

#if SKIP
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.performScrollToIndex
#endif

/// Newly composed content must lay out correctly in its first frame, not after flexibility settles over later frames.
final class FirstFrameLayoutTests: SkipUITestCase {
    // SKIP INSERT: @get:org.junit.Rule val composeRule = createAndroidComposeRule<ComponentActivity>()

    func testExpandingTilesInButtonsShareRowWidthOnFirstFrame() throws {
        #if !SKIP
        throw XCTSkip("Android layout behavior")
        #else
        composeRule.mainClock.autoAdvance = false
        composeRule.setContent {
            FirstFrameGrid().Compose()
        }
        var frames: [String] = []
        for frame in 0..<4 {
            let tile0 = composeRule.onAllNodesWithTag("first-frame-tile-0").fetchSemanticsNodes().firstOrNull()?.boundsInRoot
            let tile1 = composeRule.onAllNodesWithTag("first-frame-tile-1").fetchSemanticsNodes().firstOrNull()?.boundsInRoot
            let tile2 = composeRule.onAllNodesWithTag("first-frame-tile-2").fetchSemanticsNodes().firstOrNull()?.boundsInRoot
            frames.append("frame \(frame): tile0=\(String(describing: tile0)) tile1=\(String(describing: tile1)) tile2=\(String(describing: tile2))")
            if frame == 0 {
                guard let tile0, let tile1, let tile2 else {
                    XCTFail("tiles not laid out on the first frame: \(frames)")
                    return
                }
                XCTAssertEqual(Double(tile0.width), Double(tile1.width), accuracy: 1.0, "row tiles must share the width on the first frame: \(frames)")
                XCTAssertGreaterThan(Double(tile1.width), 50.0, "second tile collapsed on the first frame: \(frames)")
                XCTAssertGreaterThan(Double(tile2.top), Double(tile0.bottom), "second row must sit below the first on the first frame: \(frames)")
            }
            composeRule.mainClock.advanceTimeByFrame()
        }
        print(frames.joined(separator: "\n"))
        #endif
    }

    func testScrollingALongLazyStackDoesNotAccumulateFlexibleProviders() throws {
        #if !SKIP
        throw XCTSkip("Android layout behavior")
        #else
        composeRule.setContent {
            FirstFrameLazyRows().Compose()
        }
        composeRule.waitForIdle()
        let afterFirstScreen = FlexibleContentHolder.registeredProviderCount
        for index in stride(from: 20, through: 400, by: 20) {
            composeRule.onNode(hasScrollToIndexAction()).performScrollToIndex(index)
            composeRule.waitForIdle()
        }
        let afterScrolling = FlexibleContentHolder.registeredProviderCount
        // Rows scrolled out of view must unregister; only the visible (and prefetched) rows' providers remain
        XCTAssertLessThanOrEqual(afterScrolling, afterFirstScreen + 20, "flexible providers accumulated while scrolling: \(afterFirstScreen) -> \(afterScrolling)")
        #endif
    }
}

struct FirstFrameLazyRows: View {
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(0..<500, id: \.self) { index in
                    HStack {
                        Text("Row \(index)")
                            .frame(maxWidth: .infinity)
                        Button("Go") {
                        }
                    }
                }
            }
        }
    }
}

struct FirstFrameGrid: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(0..<6, id: \.self) { row in
                    HStack(spacing: 16) {
                        FirstFrameTile(index: row * 2)
                        FirstFrameTile(index: row * 2 + 1)
                    }
                }
            }
            .padding(16)
        }
    }
}

struct FirstFrameTile: View {
    let index: Int

    var body: some View {
        Button {
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "list.bullet")
                    .font(.largeTitle)
                Text(index % 2 == 1 ? "At the grocery store / market place" : "Basic phrases")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 90)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.15)))
            .accessibilityIdentifier("first-frame-tile-\(index)")
        }
        .buttonStyle(.plain)
    }
}
