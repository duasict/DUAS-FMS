package com.duas.fms

import android.content.Context
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.core.content.edit

enum class ThemeChoice(val label: String) {
    Device("Device"),
    Light("Light"),
    Dark("Dark"),
    ;

    @Composable
    fun isDark(): Boolean = when (this) {
        Device -> isSystemInDarkTheme()
        Light -> false
        Dark -> true
    }

    fun save(context: Context) = settings(context).edit { putString(KEY, name) }

    companion object {
        private const val KEY = "theme"

        private fun settings(context: Context) = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

        fun saved(context: Context): ThemeChoice {
            val name = settings(context).getString(KEY, null)
            return entries.find { it.name == name } ?: Device
        }
    }
}
