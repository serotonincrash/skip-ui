// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import org.junit.Assert.assertEquals
import org.junit.Test

@org.junit.runner.RunWith(androidx.test.ext.junit.runners.AndroidJUnit4::class)
/** Opening a sheet with a Form used to compose every visible row two or three times (tens of ms each on a phone). */
class SheetOpenRecompositionTests {
    @get:org.junit.Rule val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun sheetContentComposesOnceWhileOpening() {
        val presented = mutableStateOf(false)
        val counts = mutableMapOf<String, Int>()
        rule.setContent {
            PresentationRoot(context = ComposeContext()) { context ->
                NavigationStack {
                    Text(verbatim = "Root").sheet(isPresented = Binding(get = { presented.value }, set = { presented.value = it })) {
                        VStack { ComposeBuilder { sc: ComposeContext ->
                        SheetProbe("sheetRoot", counts).Compose(sc)
                        NavigationStack {
                            VStack { ComposeBuilder { nc: ComposeContext ->
                            SheetProbe("navRoot", counts).Compose(nc)
                            Form {
                                ComposeBuilder { c: ComposeContext ->
                                    SheetProbe("form", counts).Compose(c)
                                    for (i in 0 until 3) {
                                        HStack {
                                            ComposeBuilder { hc: ComposeContext ->
                                                SheetProbe("row$i", counts).Compose(hc)
                                                TextField("Translation", text = Binding(get = { "" }, set = { })).Compose(hc)
                                                ComposeResult.ok
                                            }
                                        }.Compose(c)
                                    }
                                    // ForEach rows are built inside their lazy items, so an item recomposition re-runs the factory
                                    ForEach(0 until 6) { i ->
                                        counts["forEach$i"] = (counts["forEach$i"] ?: 0) + 1
                                        Text(verbatim = "Row $i")
                                    }.Compose(c)
                                    ComposeResult.ok
                                }
                            }.Compose(nc)
                            ComposeResult.ok } }.navigationTitle("New phrase")
                        }.Compose(sc)
                        ComposeResult.ok } }
                    }
                }.Compose(context)
            }
        }
        rule.waitForIdle()
        rule.mainClock.autoAdvance = false
        rule.runOnIdle { presented.value = true }
        var frames = 0
        val perFrame = mutableListOf<Int>()
        while (frames < 60) {
            val before = counts.values.sum()
            rule.mainClock.advanceTimeByFrame()
            rule.waitForIdle()
            perFrame.add(counts.values.sum() - before)
            frames++
        }
        rule.mainClock.autoAdvance = true
        rule.waitForIdle()
        println("SHEETPROBE counts=$counts perFrame=$perFrame")
        // Nothing may re-render after the sheet's first composed frame. A pixel-rounding flip of the List's bottom
        // safe area adjacency re-rendered every row twice as the sheet settled, and the List's placement-animation
        // flags flipping after its first placement re-ran every ForEach row's factory
        val firstFrame = perFrame.indexOfFirst { it > 0 }
        assertEquals("No row may re-render after the first frame: $perFrame", 0, perFrame.drop(firstFrame + 1).sum())
        listOf("sheetRoot", "navRoot", "form", "row0", "row1", "row2", "forEach1", "forEach2").forEach {
            assertEquals("$it must compose once while the sheet opens", 1, counts[it])
        }
    }
}

private class SheetProbe(val key: String, val counts: MutableMap<String, Int>): View, Renderable {
    @Composable override fun Render(context: ComposeContext) {
        SideEffect { counts[key] = (counts[key] ?: 0) + 1 }
        Box(Modifier.size(1.dp))
    }
}
