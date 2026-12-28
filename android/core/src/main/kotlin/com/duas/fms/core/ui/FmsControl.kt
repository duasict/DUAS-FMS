package com.duas.fms.core.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp

/** The one look for everything that can be pressed. */
@Composable
fun FmsControl(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    selected: Boolean = false,
    shape: Shape = RoundedCornerShape(10.dp),
    role: Role = Role.Button,
    content: @Composable () -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val focused by source.collectIsFocusedAsState()
    val colors = MaterialTheme.colorScheme
    val look = modifier
        .offset { IntOffset(0, if (pressed) 1.dp.roundToPx() else 0) }
        // Only a keyboard gives focus, never a touch.
        .then(if (focused) Modifier.border(3.dp, colors.secondary, shape) else Modifier)
        .semantics { this.role = role }
    val color = if (selected) colors.primary else Color.Transparent
    val contentColor = if (selected) colors.onPrimary else colors.onSurface
    val border = BorderStroke(1.dp, if (selected) colors.primary else colors.outline)
    if (role == Role.Button) {
        Surface(onClick, look, true, shape, color, contentColor, border = border, interactionSource = source, content = content)
    } else {
        Surface(selected, onClick, look, true, shape, color, contentColor, border = border, interactionSource = source, content = content)
    }
}
