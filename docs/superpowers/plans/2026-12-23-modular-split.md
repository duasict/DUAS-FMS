# Modular Split Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Split the app into Flight Planning, Flight and Maintenance modules that fail independently.

**Architecture:** `lib/core/` holds the database plumbing and shared profile/alerts. `lib/modules/<name>/` holds each module's repository, sync and screens. `lib/integration/` copies data between modules and composes reads that need more than one.

**Tech Stack:** Flutter 3.38, sqflite_sqlcipher, sqflite_common_ffi (tests only), Supabase, Provider.

**Spec:** `docs/superpowers/specs/2026-12-23-modular-split-design.md`

## Global Constraints
- Never delete a database file.
- `modules/X` must not import `modules/Y` or `integration/` data classes.
- No cloud schema change.
- `flutter analyze` and `flutter test` are clean at every commit.

## Review Focus
- Upgrading from an old schema version: every row arrives, with the same id.
- An interrupted import: the next start imports again without duplicates.
- Planning down while a flight log is submitted: progress reaches Planning later.
- Maintenance started fresh: the empty fleet must not wipe the copies.
- A mission cancelled on one side and completed on the other: both agree afterwards.

## Tasks
- [x] **1. Stop deleting the database.** `DatabaseHelper._initDb` keeps the file and throws. Test: an unreadable file survives an open attempt.
- [x] **2. Core.** `ModuleDatabase` (open, `status`, `retry()`, `startFresh()`), `LegacyDatabase` (old file, v1 to v17 upgrades), `CoreRepository` (profile, alerts, profile mirror). Tests: import with counts, interrupted import, start fresh keeps the file, id seeding, profile mirror.
- [ ] **3. Maintenance repository.** Tests: stock codes, cycle counts, unsynced rows.
- [ ] **4. Flight repository.** Tests: copies, progress columns, equipment join against the copy.
- [ ] **5. Planning repository.** Tests: paging, crew filter, mission numbering, plan columns.
- [ ] **6. Integration.** `MissionStore`, `FleetStore`, `ModuleRegistry`. Tests: one per Review Focus line, plus each module down in turn.
- [ ] **7. Sync per module.** Tests with a fake cloud: one module failing leaves the others synced; aircraft and mission links are sent.
- [ ] **8. Switch the app over.** Providers, screens, `ModuleGate`, start-up. Remove `DatabaseHelper`. Widget test for the gate.
- [ ] **9. Move screens into modules** and add the import-boundary test.
- [ ] **10. README and full verification.**
