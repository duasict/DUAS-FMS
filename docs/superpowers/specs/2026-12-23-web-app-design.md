# Web app: design

**Status:** waiting for approval

## Intent
Give the office a web app with the same three modules as the phone app, so that
missions are planned and the fleet is managed at a desk, and flights are
recorded in the field. Decided by Chris: **plan on the web, fly on the phone**.

## Goals
- Planning, approvals, maintenance and reports on the web, in the same Supabase
  project and with the same accounts.
- A mission planned on the web reaches the pilot's phone, works there without
  signal, and its flight records come back to the web.
- One module failing does not stop the others, as on the phone.

## Non-goals
- Working offline in the browser.
- Filling in flight steps on the web.
- License scanning, the face check and phone-to-phone approval on the web.
- Editing the same record from both sides.

## What stands in the way today
| Today | Consequence |
|---|---|
| Phones only upload | A mission planned on the web would never reach a phone |
| Mission numbers are a count on each device | Two devices both create `UAS-2026-001`, and the second upload overwrites the first mission |
| Document files are uploaded, but `mission_documents` is never filled in | The web cannot tell which mission a file belongs to |
| Any member can write the approval | A high-risk mission can be approved without the CRP |
| Any signed-in user can upload to any folder, and read all of `uas-photos` | Files are not private to an organization |
| Deleting an aircraft or equipment is not uploaded | It would stay visible on the web |

The live project holds one organization, one account and no records, so none of
this needs a data conversion.

## Who does what
| | Web | Phone |
|---|---|---|
| Missions, crew, documents, flight plan, HIRA | Plan | Read, or plan a mission created on that phone |
| CRP approval | Decide | Decide online, or offline between phones |
| Equipment checklist, Fit-to-Fly, checklists, flight log | Read | Record, by the RPIC only |
| Aircraft and equipment | Manage | Read |
| Battery logs, maintenance logs, incidents | Add and read | Add and read |
| Reports and fleet summary | View and save as PDF | As today |
| Crew management, organization settings | Manage | As today |
| License scan and face check | See the result | Do |

Personal accounts have no cloud data. They keep every feature on the phone and
cannot use the web app.

## Rules
1. **A mission is planned in one place: where it was created.** The other side
   shows it read-only. A crew without signal can still create a mission.
2. **The plan locks when the flight starts.** Each saved plan has a version, and
   the flight stores the version it flew, so a change made while the phone was
   offline is visible and never silently applied.
3. **Only the RPIC's phone records the flight.** The RPIC must be a member of the
   organization. Other crew see progress read-only.
4. **The cloud hands out mission numbers.** A mission is identified by an id made
   on the device. One created offline shows "Number pending" until it syncs.
   Personal accounts keep numbering on the phone.
5. **Approval belongs to the CRP, and the server checks it.** An approval given
   offline lets the crew fly, and shows as "approved offline" until the CRP
   confirms it. Changing the HIRA clears an earlier approval.
6. **Logs are only ever added**, so the web and phones cannot overwrite each
   other's.
7. **Nothing disappears.** Aircraft and equipment are archived, and missions are
   cancelled.

## Download on the phone
- Each module downloads its own tables, after its own upload, and only what
  changed since last time. A failure in one does not stop the others.
- A record with unsent changes is never overwritten by a download.
- Planning downloads missions and passes them to Flight through
  `lib/integration/`, as it does now. If Planning is unavailable, new missions
  arrive once it is back. Missions already on the phone can be flown.
- Flight records are not downloaded to a replacement phone. They are kept in the
  cloud and shown on the web.

## The web app
- **Location:** `webapp/` in this repository. `web/` belongs to Flutter.
- **Built with:** React, TypeScript and Vite, as static files that talk to
  Supabase directly. Every permission is enforced by the database, not the page.
- **Modules:** `modules/planning`, `modules/flight` and `modules/maintenance`, each
  loaded separately and with its own error screen and retry. A test forbids
  imports between them. All three use one cloud database, so if Supabase is down
  the whole web app is down.
- **Look:** the phone app's colours and Inter font, light and dark, designed for
  1440px and 390px.
- **Map:** Leaflet with OpenStreetMap, saving the same coverage area format.
- **Reports:** pages laid out like the Annex forms, saved as PDF through the
  browser's print dialog.
- **Hosting:** any static host. Chosen together before the first release.

## Approaches considered
| Approach | Trade-off |
|---|---|
| **Separate React app (chosen)** | Made for a large screen and quick to load. Features needed on both sides are written twice. |
| Run the Flutter app in the browser | One codebase, but 14 files depend on device files, storage is SQLCipher, and the layouts are made for a phone. |
| Edit everything on both sides | Most flexible, but needs merging of simultaneous edits, on safety records. |

## Order of work
Each step is useful on its own, and gets its own plan, issue and pull request.

1. **Cloud rules.** File access per organization, approval by the CRP only, mission
   numbers, document list, archiving. The phone app is adapted to match.
2. **Download on the phone**, with plan versions and RPIC-only flight steps.
3. **Web: sign-in, dashboard and Maintenance.** Aircraft and equipment become
   read-only on organization phones at this point, not before.
4. **Web: Planning and approvals.**
5. **Web: Flight records, reports and alerts.**

## Testing
- Access rules run against a local Postgres as each role, in both organizations.
- Phone download tested with a fake cloud: unsent edits, repeats, one module down.
- Web modules tested with one failing, and checked at both widths in both themes.
- Before step 4 is released: one mission planned on the web, flown on a real phone
  without signal, and read back on the web.

## Limits
- Supabase pauses free projects that go unused, which stops the web app and sync.
  The live project had been paused. A paid plan avoids this.
- The cloud trusts the phone's license check, because the scan runs on the phone.
