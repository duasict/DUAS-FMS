# DUAS FMS Mobile

**Davao UAS Fleet Management System** — A Flutter mobile application for managing UAS/drone flight operations in compliance with CAAP RPAS Operations Manual v2.0 and PCAR regulations.

---

## Overview

DUAS FMS Mobile provides a complete end-to-end mission management workflow for Remote Pilot Certificate (RPC) holders and Chief Remote Pilots (CRP). From mission planning through post-flight documentation, the app enforces the full Annex A checklist sequence and generates compliance PDFs for each stage.

---

## Features

### Mission Management
- Create and track missions with full crew assignment (RPIC, VO/GCS, Tech)
- Guided **9-step** mission execution flow:
  1. **Document Submission** — Travel Order, Site Permission, Property Owner Consent
  2. **Flight Planning** — Coverage area mapping, weather, contingency plan
  3. **HIRA** — Hazard identification & risk assessment
  4. **Equipment Checklist** — Pre-mission gear verification with equipment locker integration
  5. **Fit-to-Fly** — Crew fitness declaration + battery slot assignment
  6. **Pre-flight Checklist** — Annex A pre-flight compliance
  7. **In-flight Checklist** — Annex A in-flight monitoring
  8. **Post-flight Checklist** — Annex A post-flight compliance
  9. **Flight Log** — Full sortie record per Annex D
- Mission status tracking: Planning, In Progress, Completed, Cancelled
- CRP advisory notes and automatic concurrence flagging when HIRA residual risk ≥ 9
- **Personal account mode** — single-operator workflow that hides crew assignment and CRP features

### Document Submission
- Submit and store mission-authorising documents locally before flight operations begin
- Supported document types: Travel Order (required), Site Permission (required, with issuing authority), Property Owner Consent (optional)
- Accepted formats: PDF, PNG, JPG
- Documents are viewable from both Mission Details and the Flight Report Log

### Equipment Locker
- Central inventory for all ground-support equipment: batteries, chargers, PPE, tools, and other items
- Per-item fields: equipment code, serial number, capacity (mAh for batteries), brand, notes
- Equipment selected during the Equipment Checklist step is logged against the mission
- Battery slots assigned during Fit-to-Fly are drawn from the locker inventory

### Hazard Identification & Risk Assessment (HIRA)
- Dynamic HIRA table with likelihood × impact scoring
- Automatic escalation: missions with any residual risk ≥ 9 require CRP concurrence before operations

### Checklists (Annex A)
- **Equipment Checklist** — Batteries, propellers, GCS/radios, UAS/RPAS airframe; equipment-used section with time-started/completed capture
- **Fit-to-Fly** — Aircraft condition, propulsion, power, payload, controller/comms, nav/sensors; battery slot assignment per aircraft configuration; time-started/completed capture
- **Pre-flight Checklist** — Mission & crew, aircraft & payload, GCS & comms, environment & safety
- **In-flight Checklist** — Launch, en-route, and contingency phases
- **Post-flight Checklist** — Aircraft inspection, documentation, maintenance actions
- **Flight Log** — Full sortie record per Annex D

### Flight Report Log
- PDF generation for all Annex A/D compliance forms (A-1 through A-8, A-11)
- Per-form download with system viewer integration
- Bulk download: select any combination of forms and export as a single ZIP
- Download All: saves every completed form to the device in one tap
- Submitted mission documents (Travel Order, Site Permission, etc.) are viewable with the Open button directly from the report screen
- Coverage area displayed in hectares or km²
- RPIC license details accessible from the report header

### Aircraft Fleet
- Register and manage aircraft (multi-rotor, VTOL)
- Track airworthiness status, serial numbers, and batteries needed per aircraft

### Battery Maintenance
- Log battery health status per cycle: Good, Degraded, Replace, Retired
- Battery health alert shown on Mission Details when the assigned aircraft's latest log shows a degraded or replace status

### License Verification
- Scan CAAP Remote Pilot Certificate via camera
- Google ML Kit OCR automatically extracts license number and expiry date
- Optional face verification: ML Kit face detection crops the ID photo for side-by-side selfie comparison

### Role System

| Role | Level | Description |
|------|-------|-------------|
| `crp` | Profile | Chief Remote Pilot — org admin |
| `pic` | Profile | Person in Command — granted on license verification |
| `vo` | Profile | Visual Observer |
| `gcs` | Profile | GCS Operator |
| `tech` | Profile | Technician |
| `rpic` | Mission crew | Remote Pilot in Command — mission-specific |

### Account Types

| Type | Description |
|------|-------------|
| `organizational` | Full multi-crew workflow with CRP concurrence |
| `personal` | Single-operator mode — crew assignment and CRP features hidden |

### Authentication & Cloud Sync
- Supabase email/password authentication
- Offline-first: encrypted SQLite is the primary local store; cloud sync pushes when online
- Synced tables: missions (with crew, HIRA, checklists, flight plan, fit-to-fly record, flight log, flight legs), aircraft, equipment, mission equipment assignments, fit-to-fly battery selections, maintenance logs, battery logs, incident reports, mission documents
- Photos are stored in the organization's own folder, and only its members can open them
- Only a CRP's decision on a mission is recorded in the cloud. An approval given between phones without signal still has to be confirmed by the CRP online
- Each module syncs separately; Data & Storage names any that still has records to send
- Unsynced-record badge in the nav bar reflects all pending tables
- Password reset via email

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Framework | Flutter 3.x (Dart SDK ^3.10.8) |
| Local DB | Encrypted SQLite via `sqflite_sqlcipher` |
| Cloud DB / Auth | Supabase (`supabase_flutter`) |
| State management | Provider |
| PDF generation | `pdf` package |
| File picking | `file_picker` |
| File opening | `open_file` |
| ZIP export | `archive` |
| OCR | Google ML Kit Text Recognition |
| Face detection | Google ML Kit Face Detection |
| Image processing | `image` |
| Fonts | Google Fonts |
| Connectivity | `connectivity_plus` |

---

## Project Structure

```
lib/
├── core/                   # Shared by every module, depends on none of them
│   ├── data/               # Profile and alerts, tables that modules keep copies of
│   ├── database/           # Opens, imports and recovers one module's database
│   ├── legacy/             # Reads the single database of v1.2.0 and older
│   └── sync/               # Cloud access and upload helpers
├── modules/
│   ├── planning/           # Missions, crew, documents, flight plan, HIRA, CRP concurrence
│   ├── flight/             # Equipment checklist, Fit-to-Fly, Annex A checklists, flight log, incidents
│   └── maintenance/        # Aircraft, equipment locker, battery and maintenance logs
│       ├── data/           # Repository: the only code that touches the module's database
│       ├── screens/
│       └── sync/           # What the module uploads
├── integration/            # Start-up, copies between modules, routes, recovery screen
├── models/                 # Mission, Aircraft, EquipmentItem, UserProfile, HiraRow, etc.
├── providers/              # ChangeNotifier providers (App, Theme, UserProfile, OrgSettings)
├── screens/                # Screens outside the modules: dashboard, mission details, reports, alerts, sign-up
├── services/               # Supabase auth, sync scheduling, PDF generation, org settings
├── theme/                  # AppTheme, AppColors, dark/light colour schemes
├── utils/                  # White-label defaults, polygon area calculation
└── widgets/                # Shared widgets
supabase/
├── schema.sql              # PostgreSQL schema with RLS policies
├── migrations/             # Changes for a database that already exists
└── seed.sql                # Initial org + CRP admin seed
test/                       # Unit, module isolation, sync and widget tests
```

---

## Modules

The app is one install made of three modules. Each has its own encrypted database, so a database that will not open takes down its own module only.

| Module | Database | Owns |
|--------|----------|------|
| Flight Planning | `fms_planning.db` | Missions, crew, documents, flight plans, HIRA |
| Flight | `fms_flight.db` | Checklists, Fit-to-Fly, equipment used, flight logs, incidents |
| Maintenance | `fms_maintenance.db` | Aircraft, equipment, battery logs, maintenance logs |
| Core (shared) | `fms_core.db` | User profile and alerts |

- **Copies instead of shared tables.** Planning and Flight keep their own copy of what they need from other modules, so a flight can be recorded while Planning or Maintenance is unavailable. Copies are brought up to date when the owner changes and at start-up.
- **Recovery.** An unavailable module shows **Try again** and **Start fresh**. Starting fresh sets the damaged file aside, never deletes it, and restores what the other modules hold a copy of.
- **Incomplete reports.** Reports name the module they are missing, and the fleet summary cannot be exported until it is back.
- **Upgrading.** Data from v1.2.0 and older is copied into the module databases on first start and the row counts are checked. The old database file is kept as a backup.
- **Imports.** A module must not import another module; `test/architecture_test.dart` fails if one does. Use `lib/integration/module_routes.dart` to open another module's screen.

---

## Getting Started

### Prerequisites
- Flutter SDK ≥ 3.10.8
- Android SDK (minSdk 24 / Android 7.0) or Xcode for iOS builds
- A Supabase project (or use the existing DUAS project credentials)

### Setup

1. **Clone the repository**
   ```bash
   git clone https://github.com/duasict/DUAS-FMS.git
   cd DUAS-FMS
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Supabase — first-time database setup**

   In the Supabase SQL Editor, run in order:
   ```
   supabase/schema.sql   ← creates all tables, RLS policies, triggers
   supabase/seed.sql     ← creates the DUAS org + initial CRP admin account
   ```

   Fill in the admin email and password at the top of `seed.sql` before running it, and do not commit them.

   A database that already exists needs the files in `supabase/migrations/` instead, in order.

4. **Run the app**
   ```bash
   flutter run
   ```
   A debug build starts with sample missions and aircraft when there is no data yet.

5. **Run the tests**
   ```bash
   flutter test
   ```

### White-labelling

Org branding is configured entirely within the app via the **Org Setup** screen (accessible after first login or from Settings). The following can be set without touching code:

- Organisation name and tagline
- Short app name (shown on the splash screen)
- Mission ID prefix (e.g. `UAS` → `UAS-2025-001`)
- Org logo (picked from the device gallery)
- Login slogan

Default fallback values live in `lib/utils/app_constants.dart` and `lib/services/org_settings_service.dart`.

---

## Database Schema

Records live on the device first and in the cloud second:

- **SQLite** (local, encrypted) — four files, one per module plus one shared (see [Modules](#modules)). Primary store, always available offline.
- **Supabase / PostgreSQL** (cloud) — sync target with full RLS multi-tenancy. Each module uploads on its own when online, so one failing does not hold back the others.

Key local tables: `missions`, `mission_crew`, `mission_flights`, `mission_documents`, `hira_rows`, `checklist_items`, `checklist_timestamps`, `flight_plans`, `fit_to_fly_records`, `fit_to_fly_batteries`, `flight_logs`, `maintenance_logs`, `battery_logs`, `incident_reports`, `equipment`, `mission_equipment`, `aircraft`, `profiles`, `alerts`.

Users cannot change their own role or organization in the cloud. A CRP does that for members of their organization, and founding an organization makes its founder CRP.

All cloud tables are isolated by `organization_id` via the `my_org_id()` RLS helper function.

---

## Compliance

Built to support documentation requirements under:
- **CAAP RPAS Operations Manual v2.0**
- **Philippine Civil Aviation Regulations (PCAR) Part 9**

Annex forms covered: A-1 (Flight Plan), A-2 (HIRA), A-3 (Equipment), A-4 (Fit-to-Fly), A-5/6/7 (Pre/In/Post-flight), A-8 (Flight Log), A-11 (Incident Report).

---

## Version

`v1.2.0` — Cloud sync live: aircraft, equipment, mission equipment assignments, fit-to-fly battery selections, mission documents retry; sync badge counts all pending tables; Android minSdk raised to 24
