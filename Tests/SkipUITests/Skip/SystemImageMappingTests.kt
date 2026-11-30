// Copyright 2026 Skip
// SPDX-License-Identifier: MPL-2.0
package skip.ui

import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.StarBorder
import org.junit.Assert.assertSame
import org.junit.Test

class SystemImageMappingTests {
    /** `star` must map to an outline star and `star.fill` to a filled one (#148: Material's Outlined.Star is filled). */
    @Test fun starIsOutlinedAndStarFillIsFilled() {
        assertSame(Icons.Outlined.StarBorder, Image.composeImageVector(named = "star"))
        assertSame(Icons.Filled.Star, Image.composeImageVector(named = "star.fill"))
    }
}
