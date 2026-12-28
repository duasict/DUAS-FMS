package com.duas.fms.maintenance

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.duas.fms.core.ui.FmsPage
import com.duas.fms.core.ui.FmsPanel

@Composable
fun MaintenanceScreen() {
    FmsPage(title = "Maintenance") {
        FmsPanel { Text("Nothing here yet.") }
    }
}
