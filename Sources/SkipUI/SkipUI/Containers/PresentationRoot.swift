// Copyright 2023–2026 Skip
// SPDX-License-Identifier: MPL-2.0
#if SKIP
import android.content.Context
import android.content.ContextWrapper
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.offset
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection

/// The root of a presentation, such as the root presentation or a sheet.
@Composable public func PresentationRoot(defaultColorScheme: ColorScheme? = nil, backgroundColor: Color? = nil, absoluteSystemBarEdges systemBarEdges: Edge.Set = .all, context: ComposeContext, content: @Composable (ComposeContext) -> Void) {
    launchUIApplicationActivity()

    let preferredColorScheme = rememberSaveable(stateSaver: context.stateSaver as! Saver<Preference<PreferredColorScheme>, Any>) { mutableStateOf(Preference<PreferredColorScheme>(key: PreferredColorSchemePreferenceKey.self)) }
    let preferredColorSchemeCollector = PreferenceCollector<PreferredColorScheme>(key: PreferredColorSchemePreferenceKey.self, state: preferredColorScheme)
    PreferenceValues.shared.collectPreferences([preferredColorSchemeCollector]) {
        let materialColorScheme = preferredColorScheme.value.reduced.colorScheme?.asMaterialTheme() ?? defaultColorScheme?.asMaterialTheme() ?? MaterialTheme.colorScheme
        MaterialTheme(colorScheme: materialColorScheme) {
            let presentationBounds = remember { mutableStateOf(Rect.Zero) }
            let layoutDirection = LocalLayoutDirection.current
            var rootModifier = Modifier
                .background(backgroundColor != nil ? androidx.compose.ui.graphics.Color.Transparent : androidx.compose.ui.graphics.Color.Black)
                .fillMaxSize()
            if systemBarEdges.contains(.leading) {
                rootModifier = rootModifier.windowInsetsPadding(windowSafeDrawingInsets().only(WindowInsetsSides.Start))
            }
            if systemBarEdges.contains(.trailing) {
                rootModifier = rootModifier.windowInsetsPadding(windowSafeDrawingInsets().only(WindowInsetsSides.End))
            }
            // Capture bounds before the ime padding: bounds that track the keyboard change the
            // safe area (and every safeArea reader) on every IME animation frame
            rootModifier = rootModifier.onGloballyPositionedInWindow { bounds in
                presentationBounds.value = bounds
            }
            if systemBarEdges.contains(.bottom) {
                rootModifier = rootModifier.windowInsetsPadding(windowKeyboardInsets())
            }
            // Resolve adaptive colors under this presentation's preferred color scheme.
            rootModifier = rootModifier.background((backgroundColor ?? Color.background).colorImpl())
            Box(modifier: rootModifier) {
                guard presentationBounds.value != Rect.Zero else {
                    return
                }
                // Cannot get accurate WindowInsets until we're in the content box. We only check top and bottom
                // because we've padded the content to within horizontal safe insets already, mirroring standard
                // Android app behavior like e.g. Settings
                // Derived so residual inset churn cannot recompose this root scope. The keyboard is
                // excluded: matching iOS, the safe area does not track the keyboard (it is avoided
                // physically by the ime padding on the root modifier)
                let safeAreaDensity = LocalDensity.current
                let safeAreaSafeDrawingInsets = windowSafeDrawingInsets()
                let safeAreaSystemBarsInsets = WindowInsets.systemBars
                let safeAreaDisplayCutoutInsets = WindowInsets.displayCutout
                let safeBounds = remember(safeAreaDensity, systemBarEdges.rawValue) { derivedStateOf {
                    let bounds = presentationBounds.value
                    var safeTop = bounds.top
                    var safeBottom = bounds.bottom
                    if systemBarEdges.contains(.top) {
                        safeTop += safeAreaSafeDrawingInsets.getTop(safeAreaDensity)
                    }
                    if systemBarEdges.contains(.bottom) {
                        // Exclude the keyboard: it is avoided physically by the ime padding on the root
                        // modifier, and matching iOS the safe area itself does not track the keyboard
                        safeBottom -= max(safeAreaSystemBarsInsets.getBottom(safeAreaDensity), safeAreaDisplayCutoutInsets.getBottom(safeAreaDensity))
                    }
                    return Rect(left: bounds.left, top: safeTop, right: bounds.right, bottom: safeBottom)
                } }.value
                let safeArea = SafeArea(presentation: presentationBounds.value, safe: safeBounds, absoluteSystemBars: systemBarEdges)
                EnvironmentValues.shared.setValues {
                    // Detect whether the app is edge to edge mode based on whether we're padding horizontally (landscape)
                    // or we have a top/bttom safe area (portrait)
                    if $0._isEdgeToEdge == nil {
                        $0.set_isEdgeToEdge(safeBounds != presentationBounds.value)
                    }
                    $0.set_safeArea(safeArea)
                    // A presentation is a new layout root: scroll axes inherited from the presenting
                    // context (e.g. a sheet presented from a button inside a ScrollView) must not
                    // leak in. Otherwise expanding content in the presentation is sized with
                    // IntrinsicSize as if it were in the presenter's scroll direction, which crashes
                    // when that content contains a lazy container: intrinsic measurement of
                    // SubcomposeLayout-based components is unsupported in Compose
                    $0.set_layoutScrollAxes(Axis.Set(rawValue: 0))
                    $0.set_scrollAxes(Axis.Set(rawValue: 0))
                    return ComposeResult.ok
                } in: {
                    // The root's ime padding already lifts content above the keyboard, and the keyboard
                    // overlaps the bottom system bar, so only pad by the part of the bottom safe inset the
                    // keyboard leaves uncovered. Padding the full inset leaves a nav-bar-high strip above the
                    // keyboard. Read in the layout phase so IME frames do not recompose
                    let contentKeyboardInsets = windowKeyboardInsets()
                    let safeBottomInsetPx = Int(presentationBounds.value.bottom - safeBounds.bottom)
                    let topAndSidesSafeArea = SafeArea(presentation: presentationBounds.value, safe: Rect(left: safeBounds.left, top: safeBounds.top, right: safeBounds.right, bottom: presentationBounds.value.bottom), absoluteSystemBars: systemBarEdges)
                    let contentModifier = Modifier.fillMaxSize().padding(topAndSidesSafeArea).layout { measurable, constraints in
                        let bottomPx = max(0, safeBottomInsetPx - contentKeyboardInsets.getBottom(safeAreaDensity))
                        let placeable = measurable.measure(constraints.offset(vertical: -bottomPx))
                        return layout(width: placeable.width, height: placeable.height + bottomPx) {
                            placeable.place(x: 0, y: 0)
                        }
                    }
                    Box(modifier: contentModifier, contentAlignment = androidx.compose.ui.Alignment.Center) {
                        content(context)
                    }
                }
            }
        }
    }
}

@Composable func launchUIApplicationActivity() {
    // Modern Skip projects will set the launch activity in Main.kt. This function exists for older projects
    var context: Context? = LocalContext.current
    var activity: ComponentActivity? = nil
    while context != nil {
        if let a = context as? ComponentActivity {
            activity = a
            break
        } else if let w = context as? ContextWrapper {
            context = w.baseContext
        } else {
            break
        }
    }
    if let activity {
        UIApplication.launch(activity)
    }
}

#endif
