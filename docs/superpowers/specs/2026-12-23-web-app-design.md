# Web app: design

**Status:** waiting for approval

## Intent
A web app with the same three modules as the phone app, sharing the same
records. Decided by Chris: **both the phone and the web have full access to all
three modules**.

## Goals
- Every step of Flight Planning, Flight and Maintenance can be done on either
  side, and started on one and finished on the other.
- The same Supabase project and accounts.
- The phone keeps working without signal, and no one's work is silently
  overwritten when it reconnects.
- One module failing does not stop the others, as on the phone.

## Non-goals
- Working offline in the browser.
- Two people typing in the same form at once and seeing each other's letters.
- Cloud storage for personal accounts. They have no organization and stay on the
  phone.

## What stands in the way today
| Today | Consequence |
|---|---|
| Phones only upload | Nothing done on the web would ever reach a phone |
| Mission numbers are a count on each device | Two devices both create `UAS-2026-001`, and the second upload overwrites the first mission |
| An upload replaces whatever the cloud has | Work done on the other side is lost |
| Document files are uploaded, but `mission_documents` is never filled in | The web cannot tell which mission a file belongs to |
| Any member can write the approval | A high-risk mission can be approved without the CRP |
| Any signed-in user can upload to any folder, and read all of `uas-photos` | Files are not private to an organization |
| Deleting an aircraft or equipment is not uploaded | It would stay visible on the other side |

The live project holds one organization, one account and no records, so none of
this needs a data conversion.

## The same on both sides
All nine mission steps, CRP approval, aircraft, equipment, battery logs,
maintenance logs, incidents, alerts, crew management, reports and fleet summary.
A role allows the same things on both.

Only these differ, because they depend on the device:

| | Phone | Web |
|---|---|---|
| Without signal | Everything | Nothing; a form being filled in is kept until the connection is back |
| Approval between two devices without signal | Yes | No, the CRP approves online |
| License scan and face check | Yes | Shows the result |
| Photos | Camera or gallery | File picker |
| Location | GPS | The browser's location, or typed in |

## When both sides change something
A mission is saved in **parts**: details and crew, documents, flight plan, HIRA,
equipment checklist, Fit-to-Fly, each flight's pre-, in- and post-flight
checklist, and flight log. Each aircraft and each equipment item is a part too.

1. **Different parts never clash.** One person can do the HIRA on the web while
   another fills in the equipment checklist on a phone.
2. **Every part has a version number.** Saving sends the version the person
   started from. If the cloud still has that version, the save goes through.
3. **If someone else saved that part first, nothing is overwritten.** The cloud
   keeps both, the part is marked "Two versions", and the RPIC or a CRP compares
   them and picks one. The other stays in the history.
4. **The careful answer applies until someone picks.** An aircraft that either
   version calls unserviceable counts as unserviceable, and a HIRA that either
   version rates high-risk needs approval.
5. **Logs and incidents are only ever added**, so they cannot clash.

## Other rules
- **The plan locks when the flight starts**, on whichever side that happens. The
  flight stores the plan version it flew. A plan change made elsewhere before that
  was known is kept as a second version, not applied.
- **The cloud hands out mission numbers.** A mission is identified by an id made
  where it was created. One created without signal shows "Number pending" until it
  syncs. Personal accounts keep numbering on the phone.
- **Approval belongs to the CRP, and the server checks it.** An approval given
  between phones without signal lets the crew fly, and shows as "approved offline"
  until the CRP confirms it. Changing the HIRA clears an earlier approval.
- **Nothing disappears.** Aircraft and equipment are archived, and missions are
  cancelled.

## Sync on the phone
- Each module uploads its changes, then downloads what changed since last time. A
  failure in one does not stop the others.
- A download never replaces a part with unsent changes.
- Planning downloads missions and passes them to Flight through
  `lib/integration/`, as it does now. If Planning is unavailable, new missions
  arrive once it is back. Missions already on the phone can be flown.
- A replacement phone gets the organization's records back after signing in.

## The web app
- **Location:** `webapp/` in this repository. `web/` belongs to Flutter.
- **Built with:** React, TypeScript and Vite, as static files that talk to
  Supabase directly. Every permission is enforced by the database, not the page.
- **Modules:** `modules/planning`, `modules/flight` and `modules/maintenance`, each
  loaded separately and with its own error screen and retry. A test forbids
  imports between them. All three use one cloud database, so if Supabase is down
  the whole web app is down, while phones carry on.
- **Checklists and risk rules** are the same data on both sides: one file in the
  repository that both apps read, so they cannot drift apart.
- **Look:** the phone app's colours and Inter font, light and dark, designed for
  1440px and 390px.
- **Map:** Leaflet with OpenStreetMap, saving the same coverage area format.
- **Reports:** pages laid out like the Annex forms, saved as PDF through the
  browser's print dialog.
- **Hosting:** any static host. Chosen together before the first release.

## Approaches considered
| Approach | Trade-off |
|---|---|
| **Separate React app, versioned parts (chosen)** | Made for a large screen, and no lost work. Each feature is written twice, and someone has to settle the occasional clash. |
| Run the Flutter app in the browser | One codebase, but 14 files depend on device files, storage is SQLCipher, and the layouts are made for a phone. |
| Last save wins | Simplest, but a phone coming back online could undo a newer safety record without anyone noticing. |
| Plan on the web, fly on the phone | No clashes, but neither side has every feature. Rejected by Chris. |

## Order of work
Each step is useful on its own, and gets its own plan, issue and pull request.

1. **Cloud rules.** File access per organization, approval by the CRP only, mission
   numbers, document list, archiving, versions. The phone app is adapted to match.
2. **Two-way sync on the phone**, with the "Two versions" screen.
3. **Web: sign-in, dashboard and Maintenance.**
4. **Web: Flight Planning and approvals.**
5. **Web: Flight.**
6. **Web: reports, alerts and crew management.**

## Testing
- Access rules run against a local Postgres as each role, in two organizations.
- Phone sync tested with a fake cloud: unsent edits, repeats, clashes, one module
  down.
- Web modules tested with one failing, and checked at both widths in both themes.
- Before step 5 is released: a mission started on the web, continued on a real phone
  without signal, changed on the web meanwhile, and finished on the web.

## Limits
- Supabase pauses free projects that go unused, which stops the web app and sync.
  The live project had been paused. A paid plan avoids this.
- The cloud trusts the phone's license check, because the scan runs on the phone.
