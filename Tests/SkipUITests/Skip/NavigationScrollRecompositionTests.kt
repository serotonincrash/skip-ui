// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.hasScrollToIndexAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertTrue
import org.junit.Test
import skip.lib.Array

/** Scrolling under a collapsing large-title navigation bar must not recompose the rows that stay visible. */
@org.junit.runner.RunWith(androidx.test.ext.junit.runners.AndroidJUnit4::class)
class NavigationScrollRecompositionTests {
    @get:org.junit.Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun assertCollapseDoesNotRecomposeRows(name: String, searchable: Boolean = false, content: (MutableMap<Int, Int>) -> View) {
        val compositions = mutableMapOf<Int, Int>()
        rule.setContent {
            PresentationRoot(context = ComposeContext()) { context ->
                val stack: View = NavigationStack(root = {
                    content(compositions).navigationTitle(Text(verbatim = "Phrases"))
                })
                val root = if (searchable) stack.searchable(text = Binding(get = { "" }, set = { })) else stack
                root.Compose(context)
            }
        }
        rule.waitForIdle()
        val initial = compositions.toMap()
        // One slow continuous drag, far enough to scroll the search field away, collapse the bar and scroll rows.
        val scrollable = rule.onNode(hasScrollToIndexAction())
        scrollable.performTouchInput { down(center) }
        for (step in 1..40) {
            scrollable.performTouchInput { moveBy(androidx.compose.ui.geometry.Offset(0f, -10f)) }
            rule.waitForIdle()
        }
        scrollable.performTouchInput { up() }
        rule.waitForIdle()
        assertTrue("$name: the drag must collapse the bar and scroll new rows into view: $compositions", compositions.size > initial.size)
        // The content's safe area changes once, when the bar comes to rest collapsed, and lazy containers must not
        // recompose their items for it (IgnoresSafeAreaLayout skips its target when its output is unchanged).
        // Reading the bar's per-frame collapse state during composition instead recomposes each row once per frame.
        val recomposed = compositions.filter { (index, count) -> count > (initial[index] ?: 1) }
        assertTrue("$name: rows recomposed on scroll frames while the title bar collapsed: $recomposed", recomposed.isEmpty())
    }

    @Test fun lazyVGridRowsDoNotRecomposeWhileTitleBarCollapses() {
        assertCollapseDoesNotRecomposeRows("LazyVGrid") { compositions ->
            ScrollView(content = {
                LazyVGrid(columns = Array(listOf(GridItem(GridItem.Size.flexible()), GridItem(GridItem.Size.flexible()))), content = {
                    ForEach(0 until 200) { index -> NavigationRowProbe(index, compositions) }
                })
            })
        }
    }

    @Test fun lazyVGridRowsDoNotRecomposeWhileSearchFieldScrollsAway() {
        assertCollapseDoesNotRecomposeRows("LazyVGrid+searchable", searchable = true) { compositions ->
            ScrollView(content = {
                LazyVGrid(columns = Array(listOf(GridItem(GridItem.Size.flexible()), GridItem(GridItem.Size.flexible()))), content = {
                    ForEach(0 until 200) { index -> NavigationRowProbe(index, compositions) }
                })
            })
        }
    }

    @Test fun lazyVStackRowsDoNotRecomposeWhileTitleBarCollapses() {
        assertCollapseDoesNotRecomposeRows("LazyVStack") { compositions ->
            ScrollView(content = {
                LazyVStack(content = {
                    ForEach(0 until 200) { index -> NavigationRowProbe(index, compositions) }
                })
            })
        }
    }

    @Test fun listRowsDoNotRecomposeWhileTitleBarCollapses() {
        assertCollapseDoesNotRecomposeRows("List") { compositions ->
            List(0 until 200) { index -> NavigationRowProbe(index, compositions) }
        }
    }
}

private class NavigationRowProbe(val index: Int, val compositions: MutableMap<Int, Int>): View, Renderable {
    @Composable override fun Render(context: ComposeContext) {
        SideEffect { compositions[index] = (compositions[index] ?: 0) + 1 }
        Box(Modifier.fillMaxWidth().height(60.dp))
    }
}
