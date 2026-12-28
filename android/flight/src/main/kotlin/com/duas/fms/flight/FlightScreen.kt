package com.duas.fms.flight

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.duas.fms.core.ui.FmsPage
import com.duas.fms.core.ui.FmsPanel

@Composable
fun FlightScreen() {
    FmsPage(title = "Flight") {
        FmsPanel { Text("Nothing here yet.") }
    }
}
