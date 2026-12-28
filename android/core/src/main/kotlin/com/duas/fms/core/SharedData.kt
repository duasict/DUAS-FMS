package com.duas.fms.core

import android.content.Context
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** The checklists, risk limits and options that the phone and web apps share. */
class SharedData(
    val checklists: Map<String, Checklist>,
    val options: Map<String, List<Option>>,
    val risk: RiskRules,
) {
    companion object {
        /** Reads the files, given a way to get each one's text by its name. */
        fun read(textOf: (String) -> String) = SharedData(
            checklists = Json.decodeFromString(textOf("checklists.json")),
            options = Json.decodeFromString(textOf("options.json")),
            risk = Json.decodeFromString(textOf("risk.json")),
        )

        fun from(context: Context) = read { name ->
            context.assets.open(name).bufferedReader().use { it.readText() }
        }
    }
}

@Serializable
data class Checklist(val title: String, val sections: List<Section>) {
    @Serializable
    data class Section(val title: String, val items: List<String>)
}

@Serializable
data class Option(val value: String, val label: String)

@Serializable
data class RiskRules(val scale: Scale, val levels: List<Level>, val approvalFrom: Int) {
    @Serializable
    data class Scale(val min: Int, val max: Int)

    @Serializable
    data class Level(val level: String, val label: String, val from: Int, val to: Int)

    /** The level of a risk score, which is likelihood times impact. */
    fun levelOf(score: Int): Level =
        requireNotNull(levels.find { score in it.from..it.to }) { "No risk level for a score of $score" }

    /** Whether a mission with these risk scores has to wait for a CRP. */
    fun needsApproval(scores: List<Int>): Boolean = scores.any { it >= approvalFrom }
}
