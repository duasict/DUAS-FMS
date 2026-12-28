package com.duas.fms

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.duas.fms.core.R as CoreR
import com.duas.fms.core.ui.FmsControl
import com.duas.fms.core.ui.FmsEaseOut
import com.duas.fms.core.ui.FmsInfo
import com.duas.fms.core.ui.FmsPage
import com.duas.fms.core.ui.FmsPanel
import com.duas.fms.core.ui.FmsPanelShape
import com.duas.fms.flight.FlightScreen
import com.duas.fms.maintenance.MaintenanceScreen
import com.duas.fms.planning.PlanningScreen
import com.duas.fms.reports.ReportsScreen

private enum class Destination(val label: String, @param:DrawableRes val icon: Int) {
    Home("Home", CoreR.drawable.fms_ic_home),
    Planning("Planning", CoreR.drawable.fms_ic_planning),
    Flight("Flight", CoreR.drawable.fms_ic_flight),
    Maintenance("Maintenance", CoreR.drawable.fms_ic_maintenance),
    Reports("Reports", CoreR.drawable.fms_ic_reports),
    Settings("Settings", CoreR.drawable.fms_ic_settings),
}

private val menu = Destination.entries - Destination.Settings
private val modules = menu - Destination.Home

@Composable
fun FmsApp(theme: ThemeChoice, onThemeChange: (ThemeChoice) -> Unit) {
    var current by rememberSaveable { mutableStateOf(Destination.Home) }
    val open = { destination: Destination -> current = destination }
    BackHandler(enabled = current != Destination.Home) { open(Destination.Home) }

    Scaffold(
        topBar = { TopBar(current, open) },
        bottomBar = { BottomMenu(current, open) },
        contentWindowInsets = WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal),
    ) { padding ->
        Crossfade(current, Modifier.padding(padding), tween(250, easing = FmsEaseOut), label = "page") { page ->
            when (page) {
                Destination.Home -> HomeScreen(open)
                Destination.Planning -> PlanningScreen()
                Destination.Flight -> FlightScreen()
                Destination.Maintenance -> MaintenanceScreen()
                Destination.Reports -> ReportsScreen()
                Destination.Settings -> SettingsScreen(theme, onThemeChange)
            }
        }
    }
}

@Composable
private fun TopBar(current: Destination, open: (Destination) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
            .padding(horizontal = 16.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Image(
                painterResource(R.drawable.ic_launcher_foreground),
                contentDescription = null,
                modifier = Modifier
                    .size(32.dp)
                    .background(colorResource(R.color.ic_launcher_background), RoundedCornerShape(8.dp)),
            )
            Text("DUAS FMS", style = MaterialTheme.typography.titleMedium)
        }
        FmsControl(selected = current == Destination.Settings, onClick = { open(Destination.Settings) }) {
            Box(Modifier.size(48.dp), Alignment.Center) {
                Icon(painterResource(Destination.Settings.icon), contentDescription = "Settings", Modifier.size(20.dp))
            }
        }
    }
}

@Composable
private fun BottomMenu(current: Destination, open: (Destination) -> Unit) {
    Column {
        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .selectableGroup()
                .windowInsetsPadding(
                    WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal),
                )
                .padding(8.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            menu.forEach { destination ->
                FmsControl(
                    selected = current == destination,
                    onClick = { open(destination) },
                    // Longer names get more room.
                    modifier = Modifier.weight(destination.label.length + 4f),
                    role = Role.Tab,
                ) {
                    Column(
                        modifier = Modifier.heightIn(min = 56.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
                    ) {
                        Icon(painterResource(destination.icon), contentDescription = null, Modifier.size(20.dp))
                        Text(
                            destination.label,
                            style = MaterialTheme.typography.labelSmall,
                            // Shrinks to stay on one line when the phone's text size is large.
                            autoSize = TextAutoSize.StepBased(
                                minFontSize = 7.sp,
                                maxFontSize = MaterialTheme.typography.labelSmall.fontSize,
                            ),
                            maxLines = 1,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun HomeScreen(open: (Destination) -> Unit) {
    FmsPage("Home") {
        modules.forEach { destination ->
            FmsControl(onClick = { open(destination) }, modifier = Modifier.fillMaxWidth(), shape = FmsPanelShape) {
                Row(
                    modifier = Modifier.heightIn(min = 76.dp).padding(horizontal = 20.dp, vertical = 16.dp),
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(painterResource(destination.icon), contentDescription = null)
                    Text(destination.label, style = MaterialTheme.typography.labelLarge)
                }
            }
        }
    }
}

@Composable
private fun SettingsScreen(theme: ThemeChoice, onThemeChange: (ThemeChoice) -> Unit) {
    FmsPage("Settings") {
        FmsPanel {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("Theme", style = MaterialTheme.typography.labelLarge)
                FmsInfo(about = "theme", text = "Device matches the light or dark setting of this phone.")
            }
            Row(Modifier.selectableGroup(), Arrangement.spacedBy(8.dp)) {
                ThemeChoice.entries.forEach { choice ->
                    FmsControl(
                        selected = theme == choice,
                        onClick = { onThemeChange(choice) },
                        modifier = Modifier.weight(1f),
                        role = Role.RadioButton,
                    ) {
                        Box(Modifier.heightIn(min = 48.dp), Alignment.Center) {
                            Text(choice.label, style = MaterialTheme.typography.labelLarge)
                        }
                    }
                }
            }
        }
    }
}
