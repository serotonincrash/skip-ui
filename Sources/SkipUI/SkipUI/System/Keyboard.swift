// Copyright 2023–2026 Skip
// SPDX-License-Identifier: MPL-2.0
#if SKIP
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.union
import androidx.compose.runtime.Composable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.LocalView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.runtime.State
import androidx.compose.ui.focus.FocusManager
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.platform.SoftwareKeyboardController
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp

/// Use to dismiss the keyboard on scroll.
///
/// - Seealso: `Modifier.scrollDismissesKeyboardMode(_:)`
struct KeyboardDismissingNestedScrollConnection: NestedScrollConnection {
    let keyboardController: State<SoftwareKeyboardController?>
    let focusManager: State<FocusManager?>
    let imeInsets: WindowInsets
    let density: Density
    let isUserScrollActive: State<Bool>

    override func onPreScroll(available: Offset, source: NestedScrollSource) -> Offset {
        guard source == NestedScrollSource.Drag,
              imeInsets.getBottom(density) > 0,
              isUserScrollActive.value else {
            return Offset.Zero
        }

        keyboardController.value?.hide()
        focusManager.value?.clearFocus()
        return Offset.Zero
    }
}

/// Returns keyboard insets owned by the current window.
///
/// - Returns: Insets that follow this window's keyboard without adopting another window's keyboard.
@Composable func windowKeyboardInsets() -> WindowInsets {
    let windowInfo = LocalWindowInfo.current
    let view = LocalView.current
    let keyboardInsets = WindowInsets.ime
    // SKIP INSERT: val isKeyboardVisible = { ViewCompat.getRootWindowInsets(view)?.isVisible(WindowInsetsCompat.Type.ime()) ?: false }
    return remember(windowInfo, view, keyboardInsets) {
        WindowKeyboardInsets(
            source: keyboardInsets,
            state: WindowKeyboardInsetsState.forWindow(view.rootView),
            isWindowFocused: { windowInfo.isWindowFocused },
            isKeyboardVisible: isKeyboardVisible
        )
    }
}

/// The window-bottom inset not covered by the keyboard, e.g. the nav-bar strip beside a keyboard.
///
/// Derived from raw pixel reads so IME animation frames, which change the keyboard inset many
/// times per transition, do not recompose the reading scope when the value is unchanged — as it
/// is through nearly the whole keyboard show/hide animation.
@Composable func imeUncoveredBottomInset() -> Dp {
    let density = LocalDensity.current
    let safeDrawingInsets = windowSafeDrawingInsets()
    let keyboardInsets = windowKeyboardInsets()
    let uncoveredPx = remember(density) { derivedStateOf {
        max(0, safeDrawingInsets.getBottom(density) - keyboardInsets.getBottom(density))
    } }.value
    return with(density) { Float(uncoveredPx).toDp() }
}

/// The window-top safe inset.
///
/// Derived because each `WindowInsets` type is one snapshot state: reading even the top of the
/// keyboard-inclusive safe drawing insets subscribes to every IME animation frame.
@Composable func windowSafeTopInset() -> Dp {
    let density = LocalDensity.current
    let safeDrawingInsets = windowSafeDrawingInsets()
    let topPx = remember(density) { derivedStateOf {
        safeDrawingInsets.getTop(density)
    } }.value
    return with(density) { Float(topPx).toDp() }
}

/// Returns safe drawing insets without inheriting another window's keyboard animation.
///
/// - Returns: The union of system bars, display cutouts and this window's keyboard insets.
@Composable func windowSafeDrawingInsets() -> WindowInsets {
    WindowInsets.systemBars.union(windowKeyboardInsets()).union(WindowInsets.displayCutout)
}

/// Retains keyboard geometry for all readers belonging to the same window.
final class WindowKeyboardInsetsState {
    private static let windows: java.util.WeakHashMap<Any, WindowKeyboardInsetsState> = java.util.WeakHashMap<Any, WindowKeyboardInsetsState>()

    var left = 0
    var top = 0
    var right = 0
    var bottom = 0

    /// Returns the shared geometry for a window's root view.
    ///
    /// - Parameter window: The root view identifying the Android window.
    /// - Returns: The retained keyboard geometry for this window.
    static func forWindow(_ window: Any) -> WindowKeyboardInsetsState {
        if let state = windows[window] {
            return state
        }

        let state = WindowKeyboardInsetsState()
        windows[window] = state
        return state
    }
}

/// Keeps keyboard geometry local to its window while allowing its keyboard to finish disappearing.
final class WindowKeyboardInsets: WindowInsets {

    private let source: WindowInsets
    private let isWindowFocused: () -> Bool
    private let isKeyboardVisible: () -> Bool

    private let state: WindowKeyboardInsetsState

    /// Creates window-scoped keyboard insets.
    ///
    /// - Parameters:
    ///   - source: The keyboard insets supplied by Android.
    ///   - state: The retained geometry shared by readers in the same window.
    ///   - isWindowFocused: Returns whether this window currently owns input focus.
    ///   - isKeyboardVisible: Returns whether Android is still showing the keyboard.
    init(
        source: WindowInsets,
        state: WindowKeyboardInsetsState,
        isWindowFocused: @escaping () -> Bool,
        isKeyboardVisible: @escaping () -> Bool
    ) {
        self.source = source
        self.state = state
        self.isWindowFocused = isWindowFocused
        self.isKeyboardVisible = isKeyboardVisible
    }

    /// Returns the left keyboard inset in pixels.
    ///
    /// - Parameters:
    ///   - density: The current display density.
    ///   - layoutDirection: The current layout direction.
    /// - Returns: This window's left inset.
    override func getLeft(density: Density, layoutDirection: LayoutDirection) -> Int {
        if self.isWindowFocused() {
            self.state.left = self.source.getLeft(density, layoutDirection)
        } else if self.state.left > 0 {
            let current = self.source.getLeft(density, layoutDirection)
            if !self.isKeyboardVisible() {
                self.state.left = min(self.state.left, current)
            }
        }

        return self.state.left
    }

    /// Returns the top keyboard inset in pixels.
    ///
    /// - Parameter density: The current display density.
    /// - Returns: This window's top inset.
    override func getTop(density: Density) -> Int {
        if self.isWindowFocused() {
            self.state.top = self.source.getTop(density)
        } else if self.state.top > 0 {
            let current = self.source.getTop(density)
            if !self.isKeyboardVisible() {
                self.state.top = min(self.state.top, current)
            }
        }

        return self.state.top
    }

    /// Returns the right keyboard inset in pixels.
    ///
    /// - Parameters:
    ///   - density: The current display density.
    ///   - layoutDirection: The current layout direction.
    /// - Returns: This window's right inset.
    override func getRight(density: Density, layoutDirection: LayoutDirection) -> Int {
        if self.isWindowFocused() {
            self.state.right = self.source.getRight(density, layoutDirection)
        } else if self.state.right > 0 {
            let current = self.source.getRight(density, layoutDirection)
            if !self.isKeyboardVisible() {
                self.state.right = min(self.state.right, current)
            }
        }

        return self.state.right
    }

    /// Returns the bottom keyboard inset in pixels.
    ///
    /// - Parameter density: The current display density.
    /// - Returns: This window's bottom inset.
    override func getBottom(density: Density) -> Int {
        if self.isWindowFocused() {
            self.state.bottom = self.source.getBottom(density)
        } else if self.state.bottom > 0 {
            let current = self.source.getBottom(density)
            if !self.isKeyboardVisible() {
                self.state.bottom = min(self.state.bottom, current)
            }
        }

        return self.state.bottom
    }
}

#endif
