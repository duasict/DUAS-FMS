package com.duas.fms.core

import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import com.duas.fms.core.ui.BubblePosition
import org.junit.Assert.assertEquals
import org.junit.Test

class BubblePositionTest {
    private fun place(left: Int, top: Int) = BubblePosition(Density(1f)).calculatePosition(
        anchorBounds = IntRect(left, top, left + 28, top + 28),
        windowSize = IntSize(390, 844),
        layoutDirection = LayoutDirection.Ltr,
        popupContentSize = IntSize(280, 70),
    )

    @Test
    fun `opens above its button`() = assertEquals(IntOffset(50, 230), place(left = 50, top = 300))

    @Test
    fun `opens below when there is no room above`() = assertEquals(IntOffset(50, 68), place(left = 50, top = 40))

    @Test
    fun `never leaves the screen`() = assertEquals(IntOffset(94, 230), place(left = 350, top = 300))
}
