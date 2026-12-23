# Modular split: design

**Status:** approved 2026-12-23

## Intent
A crew in the field must still be able to fly and log when another part of the
app breaks. Today one encrypted database backs everything, so one failure stops
the whole app, and a failed open deletes the file.

## Goals
- One installed app with three isolated modules, each with its own encrypted
  database, plus a small shared one for the profile and alerts.
- A failing module shows "unavailable" with a retry; the others keep working.
- Existing records are copied across and checked. No file is ever deleted
  automatically, and the old database stays on the device as a backup.
- The nine-step mission flow looks the same as before.

## Non-goals
- Three separately installed apps.
- Splitting the Supabase project. Each module syncs separately to the one
  existing project, and the cloud schema does not change.

## Approaches considered
| Approach | Trade-off |
|---|---|
| **One app, three isolated modules (chosen)** | Works offline, one sign-in. A native crash still ends the whole process. |
| Three apps | Full crash isolation, but three installs and sign-ins, and handing a mission over needs the cloud or a file transfer. |
| Folders only, one database | Cheap, but keeps the single point of failure. |

## Ownership
| Module | File | Owns |
|---|---|---|
| Core | `fms_core.db` | profile, alerts |
| Flight Planning | `fms_planning.db` | missions, crew, documents, flight plan, HIRA, CRP approval |
| Flight | `fms_flight.db` | equipment checklist, Fit-to-Fly, pre/in/post-flight, flight legs, flight log, incidents |
| Maintenance | `fms_maintenance.db` | aircraft, equipment locker, battery logs, maintenance logs |

## Rules
1. **A module never touches another module's code or database.** Only
   `lib/integration/` sees more than one module. A test enforces this.
2. **Copies, not joins.** Planning and Flight each hold the full mission row.
   Planning owns the plan columns, Flight owns the progress columns (step flags
   from equipment onwards, take-off and landing times, duration). Planning and
   Flight also hold a copy of the aircraft, and Flight a copy of the equipment.
3. **Owner writes first, then copies.** If the other database is down the row
   stays marked `copy_pending`, and is copied on the next start or retry.
4. **Status only moves forward** when copies are merged: planning, in progress,
   cancelled, completed.
5. **Local ids are shared and never reused.** Migration keeps them. A database
   that was started fresh begins its ids at the current Unix time.
6. **Failure is explicit.** Reports built from several modules say which part
   is missing instead of showing it as empty, and the fleet summary cannot be
   exported while incomplete.

## Migration
Each module imports its own tables from `uas_fms.db` on first open, in one
transaction, comparing row counts before it commits. One module failing to
import does not affect the others. The old file is never deleted.

## Recovery
An unavailable module offers **Try again** and, behind a confirmation, **Start
fresh**, which renames the damaged file, creates an empty database, and refills
what the other modules hold copies of. The profile is mirrored in secure
storage, so a damaged core database does not lock anyone out.

## Limits
- All databases share one key in the device keystore. If the keystore itself
  fails, every module is unavailable.
- Flight checklists and logs that were never synced exist only in the Flight
  database and its set-aside file.
- On Android the SQLCipher plugin erases a file it finds corrupt while it is open
  for writing. Every file is therefore checked read-only at start-up, but damage
  that appears while the app is running is outside our control.
