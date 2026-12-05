// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

@org.junit.runner.RunWith(androidx.test.ext.junit.runners.AndroidJUnit4::class)
class ScrollViewReaderTests {
    @get:org.junit.Rule val rule = createAndroidComposeRule<ComponentActivity>()

    /**
     * A proxy kept from the first composition must still scroll once the list is up: that is the proxy a
     * `.task { proxy.scrollTo(id) }` or `.onAppear` closure captures. On the first composition the list has not
     * contributed its scroll action yet, so a proxy that captures the action eagerly silently does nothing.
     */
    @Test fun proxyFromFirstCompositionScrollsList() {
        val compositions = mutableMapOf<Int, Int>()
        var firstProxy: ScrollViewProxy? = null
        rule.setContent {
            Box(Modifier.size(width = 200.dp, height = 400.dp)) {
                ScrollViewReader(content = { proxy ->
                    if (firstProxy == null) {
                        firstProxy = proxy
                    }
                    List(content = {
                        ForEach(0 until 200) { index -> ScrollTargetRowProbe(index, compositions) }
                    })
                }).Compose()
            }
        }
        rule.waitForIdle()
        assertFalse("Row 150 must start off screen: ${compositions.keys.sorted()}", compositions.containsKey(150))
        rule.runOnIdle { firstProxy!!.scrollTo(150) }
        rule.waitForIdle()
        assertTrue("The first composition's proxy must scroll row 150 into view: ${compositions.keys.sorted()}", compositions.containsKey(150))
    }
}

private class ScrollTargetRowProbe(val index: Int, val compositions: MutableMap<Int, Int>): View, Renderable {
    @Composable override fun Render(context: ComposeContext) {
        SideEffect { compositions[index] = (compositions[index] ?: 0) + 1 }
        Box(Modifier.fillMaxWidth().height(60.dp))
    }
}
