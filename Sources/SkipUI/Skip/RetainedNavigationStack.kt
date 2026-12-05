// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.activity.compose.PredictiveBackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.navigation3.runtime.NavEntry
import androidx.navigation3.runtime.NavKey
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.min

/**
 * Renders a navigation back stack keeping every entry beneath the top composed, like a UIKit navigation controller.
 *
 * NavDisplay disposes covered entries and rebuilds them on pop, which for bridged content is a long hitch and loses
 * whatever state was not saved. Here covered entries stay composed but are not placed once fully covered, so they
 * neither draw nor take input; only popped entries are disposed, after their pop animation.
 *
 * Push and pop slide and fade like the NavigationStack default (`slideInAndFade` / `slideOutAndFade`), and the
 * system back gesture drives an interactive pop (`slideOut`) while [isBackEnabled].
 */
@Composable
internal fun RetainedNavigationStack(
    entries: kotlin.collections.List<NavEntry<NavKey>>,
    modifier: Modifier,
    isBackEnabled: Boolean,
    onBack: () -> Unit,
    entryContent: @Composable (entry: NavEntry<NavKey>, isTop: Boolean) -> Unit
) {
    val state = remember { RetainedNavigationStackState() }
    val keys = entries.map { it.contentKey }
    val topKey = keys.lastOrNull()
    val isInitial = state.renderedEntries == null
    // Entries that left the stack keep rendering while they animate away
    state.renderedEntries?.let { previous ->
        for (entry in previous) {
            if (entry.contentKey !in keys && state.exiting.none { it.contentKey == entry.contentKey }) {
                state.exiting.add(entry)
            }
        }
    }
    state.exiting.removeAll { it.contentKey in keys }
    state.renderedEntries = entries

    val coroutineScope = rememberCoroutineScope()
    PredictiveBackHandler(enabled = isBackEnabled && entries.size > 1) { progress ->
        try {
            progress.collect { state.backProgress.snapTo(it.progress) }
            // Carry the gesture's progress into the pop animation rather than jumping back to the start
            state.committedBackProgress = state.backProgress.value
            state.backProgress.snapTo(0f)
            onBack()
        } catch (e: CancellationException) {
            coroutineScope.launch { state.backProgress.animateTo(0f, spring(stiffness = Spring.StiffnessMediumLow)) }
            throw e
        }
    }

    val belowTopKey = if (keys.size > 1) keys[keys.size - 2] else null
    Box(modifier) {
        for (entry in entries + state.exiting.toList()) {
            key(entry.contentKey) {
                val isExiting = entry.contentKey !in keys
                val isTop = !isExiting && entry.contentKey == topKey
                // Position: 0 on screen, 1 off to the trailing side (pushed in / popped out), -1 covered
                val target = if (isExiting) 1f else if (isTop) 0f else -1f
                val position = remember { Animatable(if (isInitial || !isTop) target else 1f) }
                val followsBackGesture = isTop || entry.contentKey == belowTopKey
                LaunchedEffect(target) {
                    val committed = state.committedBackProgress
                    if (committed > 0f) {
                        position.snapTo(position.value + committed)
                    }
                    position.animateTo(target, spring(stiffness = Spring.StiffnessMediumLow))
                    if (isExiting) {
                        state.exiting.removeAll { it.contentKey == entry.contentKey }
                    }
                }
                var entryModifier = Modifier
                    .fillMaxSize()
                    .layout { measurable, constraints ->
                        val placeable = measurable.measure(constraints)
                        layout(placeable.width, placeable.height) {
                            val shown = position.value + (if (followsBackGesture) state.backProgress.value else 0f)
                            if (isTop || isExiting || shown > -0.999f) {
                                placeable.place(0, 0)
                            }
                        }
                    }
                    .graphicsLayer {
                        val shown = position.value + (if (followsBackGesture) state.backProgress.value else 0f)
                        translationX = shown * size.width
                        alpha = 1f - min(1f, abs(shown))
                    }
                if (!isTop) {
                    entryModifier = entryModifier.clearAndSetSemantics {}
                }
                Box(entryModifier) {
                    entryContent(entry, isTop)
                }
            }
        }
    }
    LaunchedEffect(keys) {
        // A committed back gesture's progress is read by both of its entries' animations as they start
        withFrameNanos { }
        state.committedBackProgress = 0f
    }
}

internal class RetainedNavigationStackState {
    var renderedEntries: kotlin.collections.List<NavEntry<NavKey>>? = null
    val exiting = mutableStateListOf<NavEntry<NavKey>>()
    val backProgress = Animatable(0f)
    var committedBackProgress = 0f
}
