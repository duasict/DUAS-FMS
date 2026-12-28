package com.duas.fms.core.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.LocalMinimumInteractiveComponentSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties

val FmsEaseOut = CubicBezierEasing(0.22f, 1f, 0.36f, 1f)

/** A small (i) that opens an explanation. Back or a press outside closes it. */
@Composable
fun FmsInfo(about: String, text: String) {
    val open = remember { MutableTransitionState(false) }
    val density = LocalDensity.current
    val position = remember(density) { BubblePosition(density) }
    Box {
        // Takes only the room it shows. Presses up to 48 dp around it still count.
        CompositionLocalProvider(LocalMinimumInteractiveComponentSize provides Dp.Unspecified) {
            FmsControl(
                onClick = { open.targetState = true },
                modifier = Modifier.semantics { contentDescription = "About $about" },
                shape = CircleShape,
            ) {
                Box(Modifier.size(28.dp).clearAndSetSemantics {}, Alignment.Center) {
                    Text("i", style = MaterialTheme.typography.labelLarge)
                }
            }
        }
        // Stays until it has faded out.
        if (open.currentState || open.targetState) {
            Popup(position, { open.targetState = false }, PopupProperties(focusable = true)) {
                AnimatedVisibility(
                    visibleState = open,
                    enter = fadeIn(tween(200, easing = FmsEaseOut)),
                    exit = fadeOut(tween(200, easing = FmsEaseOut)),
                ) {
                    Text(
                        text,
                        modifier = Modifier
                            .widthIn(max = 280.dp)
                            .background(MaterialTheme.colorScheme.background, FmsPanelShape)
                            .border(1.dp, MaterialTheme.colorScheme.outline, FmsPanelShape)
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        color = MaterialTheme.colorScheme.onBackground,
                        style = MaterialTheme.typography.bodyLarge,
                    )
                }
            }
        }
    }
}

/** Above its button when there is room, otherwise below, and always on the screen. */
internal class BubblePosition(private val density: Density) : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset = with(density) {
        val edge = 16.dp.roundToPx()
        val above = anchorBounds.top - popupContentSize.height
        val x = anchorBounds.left.coerceAtMost(windowSize.width - popupContentSize.width - edge).coerceAtLeast(edge)
        IntOffset(x, if (above >= edge) above else anchorBounds.bottom)
    }
}
