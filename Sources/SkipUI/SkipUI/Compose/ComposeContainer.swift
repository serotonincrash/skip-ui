// Copyright 2023–2026 Skip
// SPDX-License-Identifier: MPL-2.0
#if SKIP
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier

/// Rank for monotonic merge: higher means stronger cross-axis expansion intent (issue #389 loop).
private func composeFlexibleExpansionRank(_ value: Float?) -> Int {
    guard let value else { return 0 }
    if value == Float.flexibleFill { return 4 }
    if value == Float.flexibleSpace { return 3 }
    if value == Float.flexibleUnknownWithSpace { return 2 }
    if value == Float.flexibleUnknownNonExpanding { return 1 }
    return 0
}

/// Keeps the stronger expansion classification so SideEffects cannot oscillate downward between frames.
private func composeFlexibleMergedMax(_ current: Float?, _ proposed: Float?) -> Float? {
    if composeFlexibleExpansionRank(proposed) > composeFlexibleExpansionRank(current) {
        return proposed
    }
    return current
}

/// The flexibility a container takes on from one child's flexible max.
private func composeFlexibleContentContribution(_ childMax: Float?) -> Float? {
    guard let childMax else {
        return nil
    }
    if childMax.isFlexibleExpanding {
        return childMax == Float.flexibleFill ? Float.flexibleFill : Float.flexibleUnknownWithSpace
    }
    return Float.flexibleUnknownNonExpanding
}

/// Flexibility reported by a container's children during the current composition.
///
/// Children report through the environment as they compose, which is after the container built its own modifier.
/// The container's snapshot state only learns of them in a side effect, a frame later, so a freshly composed
/// hierarchy used to lay out with stale flexibility for one frame per nesting level. This plain holder is filled
/// during composition and read at measure time, so the first frame already reflects the content.
///
/// Child containers register providers rather than values. A provider stays registered exactly while its child is
/// composed (it is removed when the child leaves composition), so a lazy container whose rows come and go while it
/// does not itself recompose holds only its current rows' providers.
final class FlexibleContentHolder {
    /// Providers registered across all holders, for tests that guard against unbounded growth.
    static var registeredProviderCount = 0

    var width: Float? = nil
    var height: Float? = nil
    let widthProviders: kotlin.collections.MutableSet<() -> Float?> = mutableSetOf()
    let heightProviders: kotlin.collections.MutableSet<() -> Float?> = mutableSetOf()

    /// Clears directly reported values before children re-report them; providers are managed by their children.
    func reset() {
        width = nil
        height = nil
    }

    func registerWidth(_ provider: () -> Float?) {
        if widthProviders.add(provider) {
            Self.registeredProviderCount += 1
        }
    }

    func unregisterWidth(_ provider: () -> Float?) {
        if widthProviders.remove(provider) {
            Self.registeredProviderCount -= 1
        }
    }

    func registerHeight(_ provider: () -> Float?) {
        if heightProviders.add(provider) {
            Self.registeredProviderCount += 1
        }
    }

    func unregisterHeight(_ provider: () -> Float?) {
        if heightProviders.remove(provider) {
            Self.registeredProviderCount -= 1
        }
    }

    func widthMax(merging state: Float?) -> Float? {
        var result = composeFlexibleMergedMax(state, width)
        for provider in widthProviders {
            result = composeFlexibleMergedMax(result, composeFlexibleContentContribution(provider()))
        }
        return result
    }

    func heightMax(merging state: Float?) -> Float? {
        var result = composeFlexibleMergedMax(state, height)
        for provider in heightProviders {
            result = composeFlexibleMergedMax(result, composeFlexibleContentContribution(provider()))
        }
        return result
    }
}

/// Composable to handle sizing and layout in a SwiftUI-like way for containers that compose child content.
///
/// - Seealso: `ComposeFlexibleContainer(...)`
@Composable public func ComposeContainer(axis: Axis? = nil, eraseAxis: Bool = false, scrollAxes: Axis.Set = [], modifier: Modifier = Modifier, fixedWidth: Bool = false, fillWidth: Bool = false, fixedHeight: Bool = false, fillHeight: Bool = false, then: Modifier = Modifier, content: @Composable (Modifier) -> Void) {
    ComposeFlexibleContainer(axis: axis, eraseAxis: eraseAxis, scrollAxes: scrollAxes, modifier: modifier, fixedWidth: fixedWidth, flexibleWidthMax: fillWidth ? Float.flexibleFill : nil, fixedHeight: fixedHeight, flexibleHeightMax: fillHeight ? Float.flexibleFill : nil, then: then, content: content)
}

/// Composable to handle sizing and layout in a SwiftUI-like way for containers that compose child content.
///
/// In Compose, containers are not perfectly layout neutral. A container that wants to expand must use the proper
/// modifier, rather than relying on its content. Additionally, a single 'fillMaxWidth' child will consume all
/// remaining space, pushing subsequent children out.
///
/// Having to explicitly set a modifier in order to expand within a parent in Compose is problematic for containers that
/// want to fit content. The container only wants to expand if it has content that wants to expand. It can't know this
/// until it composes its content. The code in this function sets triggers on the environment values that we use in
/// flexible layout so that if the container content uses them, the container itself can recompose with the appropriate
/// expansion to match its content. Note that this generally only affects final layout when an expanding child is in a
/// container that is itself in a container, and it has to share space with other members of the parent container.
@Composable public func ComposeFlexibleContainer(axis: Axis? = nil, eraseAxis: Bool = false, scrollAxes: Axis.Set = [], modifier: Modifier = Modifier, fixedWidth: Bool = false, flexibleWidthIdeal: Float? = nil, flexibleWidthMin: Float? = nil, flexibleWidthMax: Float? = nil, fixedHeight: Bool = false, flexibleHeightIdeal: Float? = nil, flexibleHeightMin: Float? = nil, flexibleHeightMax: Float? = nil, then: Modifier = Modifier, initialContentFlexibleWidthMax: Float? = nil, content: @Composable (Modifier) -> Void) {
    // Use remembered flexible values to recompose on change
    let contentFlexibleWidthMax = remember { mutableStateOf(flexibleWidthMax ?? initialContentFlexibleWidthMax) }
    let contentFlexibleHeightMax = remember { mutableStateOf(flexibleHeightMax) }
    // Children re-report as they compose below
    let contentFlexible = remember { FlexibleContentHolder() }
    contentFlexible.reset()
    // Our own content-derived maxes, resolved at measure time. Remembered so the modifiers built from them compare
    // equal across compositions and do not defeat skipping of everything that takes our modifier
    let widthMaxProvider: () -> Float? = remember { { contentFlexible.widthMax(merging: contentFlexibleWidthMax.value) } }
    let heightMaxProvider: () -> Float? = remember { { contentFlexible.heightMax(merging: contentFlexibleHeightMax.value) } }
    // Child containers whose own max derives from their content report a provider instead of a value. Remembered
    // so the environment value keeps its identity: every child container reads it, and a new closure per
    // composition would recompose them all whenever this container recomposes
    let lazyFlexibleWidth: @Composable (Float?, Float?, () -> Float?) -> Modifier = remember {
        { ideal, min, maxProvider in
            contentFlexible.registerWidth(maxProvider)
            DisposableEffect(maxProvider) {
                onDispose {
                    contentFlexible.unregisterWidth(maxProvider)
                }
            }
            SideEffect {
                contentFlexibleWidthMax.value = composeFlexibleMergedMax(contentFlexibleWidthMax.value, composeFlexibleContentContribution(maxProvider()))
            }
            if let lazyModifier = EnvironmentValues.shared._flexibleWidthModifierLazy {
                return lazyModifier(ideal, min, maxProvider)
            }
            return flexibleFillWidthLazy(maxProvider).applyNonExpandingFlexibleWidth(ideal: ideal, min: min, max: nil)
        }
    }
    let lazyFlexibleHeight: @Composable (Float?, Float?, () -> Float?) -> Modifier = remember {
        { ideal, min, maxProvider in
            contentFlexible.registerHeight(maxProvider)
            DisposableEffect(maxProvider) {
                onDispose {
                    contentFlexible.unregisterHeight(maxProvider)
                }
            }
            SideEffect {
                contentFlexibleHeightMax.value = composeFlexibleMergedMax(contentFlexibleHeightMax.value, composeFlexibleContentContribution(maxProvider()))
            }
            if let lazyModifier = EnvironmentValues.shared._flexibleHeightModifierLazy {
                return lazyModifier(ideal, min, maxProvider)
            }
            return flexibleFillHeightLazy(maxProvider).applyNonExpandingFlexibleHeight(ideal: ideal, min: min, max: nil)
        }
    }

    // Create the correct modifier for the current values and content
    var modifier = modifier
    let inheritedLayoutScrollAxes = EnvironmentValues.shared._layoutScrollAxes
    var totalLayoutScrollAxes = inheritedLayoutScrollAxes
    if fixedWidth || flexibleWidthMax?.isFlexibleNonExpandingMax == true || flexibleWidthMin?.isFlexibleNonExpandingMin == true || axis == .vertical {
        totalLayoutScrollAxes.remove(Axis.Set.horizontal)
    }
    if !fixedWidth {
        if flexibleWidthMax?.isFlexibleExpanding != true && contentFlexibleWidthMax.value?.isFlexibleExpanding == true && inheritedLayoutScrollAxes.contains(Axis.Set.horizontal) {
            // We must use IntrinsicSize.Max for fills in a scroll direction because Compose's fillMax modifiers
            // have no effect in the scroll direction. Flexible values can influence intrinsic measurement
            let minValue = flexibleWidthMin?.isFlexibleNonExpandingMin == true ? flexibleWidthMin : nil
            let maxValue = flexibleWidthMax?.isFlexibleNonExpandingMax == true ? flexibleWidthMax : nil
            modifier = modifier.flexibleWidth(min: minValue, max: maxValue).width(IntrinsicSize.Max)
        } else if flexibleWidthMax == nil, let lazyFlexibleWidth = EnvironmentValues.shared._flexibleWidthLazy {
            // Our max derives from content that has not composed yet: resolve it when our parent measures us
            modifier = modifier.then(lazyFlexibleWidth(flexibleWidthIdeal, flexibleWidthMin, widthMaxProvider))
        } else {
            let max: Float? = flexibleWidthMax ?? contentFlexibleWidthMax.value
            if flexibleWidthIdeal != nil || flexibleWidthMin != nil || max != nil {
                modifier = modifier.flexibleWidth(ideal: flexibleWidthIdeal, min: flexibleWidthMin, max: max)
            }
        }
    }
    if fixedHeight || flexibleHeightMax?.isFlexibleNonExpandingMax == true || flexibleHeightMin?.isFlexibleNonExpandingMin == true || axis == .horizontal {
        totalLayoutScrollAxes.remove(Axis.Set.vertical)
    }
    if !fixedHeight {
        if flexibleHeightMax?.isFlexibleExpanding != true && contentFlexibleHeightMax.value?.isFlexibleExpanding == true && inheritedLayoutScrollAxes.contains(Axis.Set.vertical) {
            // We must use IntrinsicSize.Max for fills in a scroll direction because Compose's fillMax modifiers
            // have no effect in the scroll direction. Flexible values can influence intrinsic measurement
            let minValue = flexibleHeightMin?.isFlexibleNonExpandingMin == true ? flexibleHeightMin : nil
            let maxValue = flexibleHeightMax?.isFlexibleNonExpandingMax == true ? flexibleHeightMax : nil
            modifier = modifier.flexibleHeight(min: minValue, max: maxValue).height(IntrinsicSize.Max)
        } else if flexibleHeightMax == nil, let lazyFlexibleHeight = EnvironmentValues.shared._flexibleHeightLazy {
            // Our max derives from content that has not composed yet: resolve it when our parent measures us
            modifier = modifier.then(lazyFlexibleHeight(flexibleHeightIdeal, flexibleHeightMin, heightMaxProvider))
        } else {
            let max: Float? = flexibleHeightMax ?? contentFlexibleHeightMax.value
            if flexibleHeightIdeal != nil || flexibleHeightMin != nil || max != nil {
                modifier = modifier.flexibleHeight(ideal: flexibleHeightIdeal, min: flexibleHeightMin, max: max)
            }
        }
    }

    totalLayoutScrollAxes.formUnion(scrollAxes)
    let inheritedScrollAxes = EnvironmentValues.shared._scrollAxes
    let totalScrollAxes = inheritedScrollAxes.union(scrollAxes)

    modifier = modifier.then(then)
    EnvironmentValues.shared.setValues {
        // Setup the initial environment before rendering the container content
        if let axis {
            $0.set_layoutAxis(axis)
        } else if eraseAxis {
            $0.set_layoutAxis(nil)
        }
        if totalLayoutScrollAxes != inheritedLayoutScrollAxes {
            $0.set_layoutScrollAxes(totalLayoutScrollAxes)
        }
        if totalScrollAxes != inheritedScrollAxes {
            $0.set_scrollAxes(totalScrollAxes)
        }

        // Reset the container layout because this is a new container. A directional container like 'HStack' or 'VStack' will set
        // the correct layout before rendering in the content block below, so that its own children can distribute available space
        $0.set_flexibleWidthModifier(nil)
        $0.set_flexibleHeightModifier(nil)
        $0.set_flexibleWidthModifierLazy(nil)
        $0.set_flexibleHeightModifierLazy(nil)
        $0.set_horizontalStackVerticalAlignmentKey(nil)

        // Set the 'flexibleWidth' and 'flexibleHeight' blocks to trigger a side effect to update our container's expansion state, which
        // can cause it to recompose and recalculate its own modifier. We must use `SideEffect` or the recomposition never happens
        $0.set_flexibleWidth { ideal, min, max in
            contentFlexible.width = composeFlexibleMergedMax(contentFlexible.width, composeFlexibleContentContribution(max))
            var defaultModifier: Modifier = Modifier
            if max?.isFlexibleExpanding == true {
                if max == Float.flexibleFill {
                    SideEffect {
                        let prev = contentFlexibleWidthMax.value
                        let merged = composeFlexibleMergedMax(prev, Float.flexibleFill)
                        contentFlexibleWidthMax.value = merged
                    }
                } else if contentFlexibleWidthMax.value != Float.flexibleFill {
                    // max must be flexibleSpace or flexibleUnknownWithSpace
                    SideEffect {
                        let prev = contentFlexibleWidthMax.value
                        let merged = composeFlexibleMergedMax(prev, Float.flexibleUnknownWithSpace)
                        contentFlexibleWidthMax.value = merged
                    }
                }
                defaultModifier = Modifier.fillMaxWidth()
            } else if max != nil && contentFlexibleWidthMax.value == nil {
                SideEffect {
                    let prev = contentFlexibleWidthMax.value
                    let merged = composeFlexibleMergedMax(prev, Float.flexibleUnknownNonExpanding)
                    contentFlexibleWidthMax.value = merged
                }
            }
            return EnvironmentValues.shared._flexibleWidthModifier?(ideal, min, max)
                ?? defaultModifier.applyNonExpandingFlexibleWidth(ideal: ideal, min: min, max: max)
        }
        $0.set_flexibleHeight { ideal, min, max in
            contentFlexible.height = composeFlexibleMergedMax(contentFlexible.height, composeFlexibleContentContribution(max))
            var defaultModifier: Modifier = Modifier
            if max?.isFlexibleExpanding == true {
                if max == Float.flexibleFill {
                    SideEffect {
                        let prev = contentFlexibleHeightMax.value
                        let merged = composeFlexibleMergedMax(prev, Float.flexibleFill)
                        contentFlexibleHeightMax.value = merged
                    }
                } else if contentFlexibleHeightMax.value != Float.flexibleFill {
                    // max must be flexibleSpace or flexibleUnknownWithSpace
                    SideEffect {
                        let prev = contentFlexibleHeightMax.value
                        let merged = composeFlexibleMergedMax(prev, Float.flexibleUnknownWithSpace)
                        contentFlexibleHeightMax.value = merged
                    }
                }
                defaultModifier = Modifier.fillMaxHeight()
            } else if max != nil && contentFlexibleHeightMax.value == nil {
                SideEffect {
                    let prev = contentFlexibleHeightMax.value
                    let merged = composeFlexibleMergedMax(prev, Float.flexibleUnknownNonExpanding)
                    contentFlexibleHeightMax.value = merged
                }
            }
            return EnvironmentValues.shared._flexibleHeightModifier?(ideal, min, max)
                ?? defaultModifier.applyNonExpandingFlexibleHeight(ideal: ideal, min: min, max: max)
        }
        // Child containers whose own max derives from their content report a provider instead of a value
        $0.set_flexibleWidthLazy(lazyFlexibleWidth)
        $0.set_flexibleHeightLazy(lazyFlexibleHeight)
        return ComposeResult.ok
    } in: {
        // Render the container content with the above environment setup
        content(modifier)
    }
}
#endif
