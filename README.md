# DUAS FMS

Flight management for drone operations: planning, flight records and maintenance.

There are two apps that share one cloud project. The phone app also works without a signal. Both are at an early stage: people can sign in and set up their organization in the web app, but flights cannot be recorded yet.

| Folder | What it is |
| --- | --- |
| [`android`](android) | Phone app for Android 8 and newer (Kotlin, Jetpack Compose) |
| [`webapp`](webapp) | Web app (React, TypeScript, Vite) |
| [`shared`](shared) | Checklists, risk limits and options that both apps read |
| [`supabase`](supabase) | Cloud database, its access rules and their tests |

## Phone app

Open the `android` folder in Android Studio, or build it from a terminal with JDK 21 and the Android SDK:

```sh
cd android
./gradlew :app:installDebug             # install on a connected phone
./gradlew lint testDebugUnitTest        # check and test
```

Each section (planning, flight, maintenance, reports) is its own Gradle module that can only use `core`.

## Web app

Needs Node.js 22.12 or newer.

```sh
cd webapp
npm install
npm run dev                             # open while working on it
npm run lint && npm test                # check and test
npm run build                           # finished files in dist, for any static host
```

It uses the live cloud project. To use another one, put its address and public key in `webapp/.env.local`:

```sh
VITE_CLOUD_URL=https://example.supabase.co
VITE_CLOUD_KEY=sb_publishable_example
```

Accounts are confirmed, and forgotten passwords replaced, with a 6-digit code by email. The project's email templates for sign-up, password reset and email change therefore have to contain `{{ .Token }}`.

Each section loads separately, so one that fails leaves the rest working. A test keeps them from using each other's code.

## Cloud rules

The tests run in a throwaway database and need PostgreSQL installed. They never touch the live project.

```sh
sh supabase/tests/run.sh
```

Every pull request runs all of these checks.

## Prototype

The first version, built with Flutter, was a prototype and is no longer used. It is kept in the [`legacy/flutter`](https://github.com/duasict/DUAS-FMS/tree/legacy/flutter) branch.
