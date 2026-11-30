// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertEquals
import org.junit.Test

@org.junit.runner.RunWith(androidx.test.ext.junit.runners.AndroidJUnit4::class)
class NavigationDuplicatePushTests {
    @get:org.junit.Rule val rule = createAndroidComposeRule<ComponentActivity>()

    /**
     * Pushing a value that is already on the stack (a double tap on a row) must stack a second screen as SwiftUI does.
     * Both pushes used to get the same back stack key, and with covered screens kept composed Compose threw
     * "Key SkipNavigationStackPushKey was used multiple times".
     */
    @Test fun pushingTheSameValueTwiceStacksTwoScreens() {
        val path = mutableStateOf(NavigationPath())
        val liveScreens = mutableSetOf<Any>()
        rule.setContent {
            PresentationRoot(context = ComposeContext()) { context ->
                NavigationStack(path = Binding(get = { path.value }, set = { path.value = it }), root = {
                    Text(verbatim = "Root").navigationDestination(for_ = Int::class) { value -> LiveScreenProbe(value, liveScreens) }
                }).Compose(context)
            }
        }
        rule.waitForIdle()
        rule.runOnIdle { path.value = NavigationPath(elements = skip.lib.arrayOf(5)) }
        rule.waitForIdle()
        assertEquals("The first push must show one screen", 1, liveScreens.size)
        rule.runOnIdle { path.value = NavigationPath(elements = skip.lib.arrayOf(5, 5)) }
        rule.waitForIdle()
        assertEquals("A repeated push must stack a second, separate screen", 2, liveScreens.size)

        // Popping both returns to the root without leaking either screen
        rule.runOnIdle { path.value = NavigationPath() }
        rule.waitForIdle()
        rule.mainClock.advanceTimeBy(2000)
        rule.waitForIdle()
        assertEquals("Popped screens must be disposed", 0, liveScreens.size)
    }
}

/** Counts its live compositions: each pushed screen remembers its own token while it is composed. */
private class LiveScreenProbe(val value: Int, val liveScreens: MutableSet<Any>): View, Renderable {
    @Composable override fun Render(context: ComposeContext) {
        val token = remember { Any() }
        DisposableEffect(token) {
            liveScreens.add(token)
            onDispose { liveScreens.remove(token) }
        }
        Box(Modifier.fillMaxSize())
    }
}
