package com.duas.fms.core

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class SharedDataTest {
    private val shared = SharedData.read { name -> File("../../shared/$name").readText() }

    @Test
    fun `risk levels follow the operations manual`() {
        assertEquals(listOf("low", "low"), listOf(1, 4).map { shared.risk.levelOf(it).level })
        assertEquals(listOf("medium", "medium"), listOf(5, 8).map { shared.risk.levelOf(it).level })
        assertEquals(listOf("high", "high"), listOf(9, 25).map { shared.risk.levelOf(it).level })
    }

    @Test
    fun `a score outside the matrix is refused`() {
        assertThrows(IllegalArgumentException::class.java) { shared.risk.levelOf(0) }
        assertThrows(IllegalArgumentException::class.java) { shared.risk.levelOf(26) }
    }

    @Test
    fun `one hazard of 9 or more needs approval`() {
        assertFalse(shared.risk.needsApproval(listOf(8, 8, 8)))
        assertTrue(shared.risk.needsApproval(listOf(1, 9)))
        assertFalse(shared.risk.needsApproval(emptyList()))
    }

    @Test
    fun `no checklist question is missing`() {
        val counts = shared.checklists.mapValues { (_, list) -> list.sections.sumOf { it.items.size } }
        assertEquals(
            mapOf("equipment" to 15, "fit_to_fly" to 15, "preflight" to 20, "inflight" to 13, "postflight" to 16),
            counts,
        )
    }

    @Test
    fun `options are read with their labels`() {
        assertEquals("Chief Remote Pilot", shared.options.getValue("memberRoles").first { it.value == "crp" }.label)
    }
}
