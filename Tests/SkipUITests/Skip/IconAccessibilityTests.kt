// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import org.junit.Assert.assertEquals
import org.junit.Test

@org.junit.runner.RunWith(androidx.test.ext.junit.runners.AndroidJUnit4::class)
class IconAccessibilityTests {
    @get:org.junit.Rule val rule = createAndroidComposeRule<ComponentActivity>()

    private fun mergedDescription(label: String): kotlin.collections.List<String> =
        rule.onNodeWithContentDescription(label, substring = false).fetchSemanticsNode().config.getOrNull(SemanticsProperties.ContentDescription) ?: emptyList<String>()

    /**
     * An accessibility label replaces the descriptions of what it labels, as in SwiftUI. Compose appends child
     * descriptions, so TalkBack read a labelled icon button as "Play, play.fill".
     */
    @Test fun accessibilityLabelHidesSymbolNames() {
        rule.setContent {
            PresentationRoot(context = ComposeContext()) { context ->
                VStack {
                    ComposeBuilder { c: ComposeContext ->
                        Button(action = {}, label = { Image(systemName = "play.fill") }).accessibilityLabel("Play").Compose(c)
                        Button(action = {}, label = { Image(systemName = "star") }).buttonStyle(PlainButtonStyle.plain).accessibilityLabel("Add to favorites").Compose(c)
                        Image(systemName = "person.crop.circle").accessibilityLabel("Added by you").Compose(c)
                        Button("Share", systemImage = "square.and.arrow.up", action = {}).Compose(c)
                        Button(action = {}, label = { Label("Add phrase", systemImage = "plus").labelStyle(LabelStyle.iconOnly) }).Compose(c)
                        Image(systemName = "magnifyingglass").Compose(c)
                        ComposeResult.ok
                    }
                }.Compose(context)
            }
        }
        rule.waitForIdle()
        assertEquals(listOf("Play"), mergedDescription("Play"))
        assertEquals(listOf("Add to favorites"), mergedDescription("Add to favorites"))
        assertEquals(listOf("Added by you"), mergedDescription("Added by you"))
        assertEquals("A labelled image must not leave its symbol name as a separate node", 0,
            rule.onAllNodesWithContentDescription("person.crop.circle", useUnmergedTree = true).fetchSemanticsNodes().size)
        assertEquals("A titled Label's icon must not add its symbol name", 0,
            rule.onAllNodesWithContentDescription("square.and.arrow.up", useUnmergedTree = true).fetchSemanticsNodes().size)
        assertEquals("An icon-only Label must read its hidden title", listOf("Add phrase"), mergedDescription("Add phrase"))
        // An unlabelled symbol keeps its name, its only description
        assertEquals(listOf("magnifyingglass"), mergedDescription("magnifyingglass"))
    }
}
