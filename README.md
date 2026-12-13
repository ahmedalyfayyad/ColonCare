# ColonCareFi

**ColonCareFi** is a colon-health management platform that combines a **Flutter** mobile client, a **React** web care dashboard, and **Firebase** (Authentication, Firestore, Storage). The system supports AI-assisted image insights, medicine adherence, and operational visibility for authorized staff.

This document summarizes **requirements**, **UML-style views** (use case, class, sequence), and the **front-end** architecture. For deep mobile implementation notes, see [`App/README.md`](App/README.md).

---

## Table of contents

1. [Functional requirements](#1-functional-requirements)  
2. [Non-functional requirements](#2-non-functional-requirements)  
3. [Use case diagram](#3-use-case-diagram)  
4. [Class diagram](#4-class-diagram)  
5. [Sequence diagrams](#5-sequence-diagrams)  
6. [Front end](#6-front-end)  
7. [Repository layout](#7-repository-layout)  
8. [Getting started](#8-getting-started)

---

## 1. Functional requirements

Requirements are grouped by major product area. IDs are stable references for traceability (e.g., in design reviews or test plans).

### 1.1 Mobile application (`App/` — Flutter)

| ID | Requirement |
|----|-------------|
| **M-AUTH-01** | Users can register and sign in with **email and password** via Firebase Authentication. |
| **M-AUTH-02** | Users can reset passwords and maintain a persisted session (token refresh / local session handling). |
| **M-PROF-01** | Users can view and update **profile** information stored in Firestore. |
| **M-MED-01** | Users can create and manage **medicine reminders** (schedule, intervals, active/inactive, last taken). |
| **M-MED-02** | Users can record **doses taken / skipped** and view adherence-oriented history (`medicine_taken_status`). |
| **M-PRED-01** | Users can submit **colon-related images** for **ML inference**; results (prediction, confidence, OOD flags, etc.) are stored and shown in the app. |
| **M-AI-01** | Users can interact with an **AI assistant** (HTTP-backed) with conversational UX. |
| **M-HEALTH-01** | Users can complete **health check** questionnaires on a configurable cadence. |
| **M-BMI-01** | Users can use a **BMI** calculator with history. |
| **M-NOTIF-01** | The app supports **notifications / background work** aligned with medicine reminders (platform-specific). |

### 1.2 Web dashboard (`Dashboard/` — React)

| ID | Requirement |
|----|-------------|
| **D-AUTH-01** | Staff sign in with **email/password**; session is managed by Firebase Auth (`onAuthStateChanged`). |
| **D-DATA-01** | Authenticated users can open a **patient record** view backed by Firestore collections: `users`, `predictions`, `medicines`, `medicine_taken_status`, `medicine_reminders`. |
| **D-ADMIN-01** | Users with the **`dashboardAdmin` custom claim** can open a **people directory** and **impersonate (“view as”)** another user’s UID to inspect that patient’s data. |
| **D-ADMIN-02** | Dashboard admins can **bulk-fetch** documents for export (subject to security rules and scripts). |
| **D-EXP-01** | Authorized workflows can **export** a dataset snapshot (e.g., **Excel** and **ZIP of CSVs**) for the effective user. |
| **D-CFG-01** | If Firebase web keys are missing or invalid, the UI surfaces a **configuration** message (see `.env` / `.env.example`). |

### 1.3 Platform and integration (shared)

| ID | Requirement |
|----|-------------|
| **P-DATA-01** | **Firestore** is the system of record for user-linked health artifacts (predictions, medicines, reminders, adherence). |
| **P-DATA-02** | **Firebase Storage** is used for file assets where configured (mobile). |
| **P-SEC-01** | Access to data is enforced by **Firebase Auth identity** and **Firestore Security Rules** (deployed from repo tooling where applicable). |

---

## 2. Non-functional requirements

| Area | ID | Requirement |
|------|-----|-------------|
| **Security** | **N-SEC-01** | All externally visible APIs and Firebase endpoints are accessed over **HTTPS**; credentials and tokens must not be logged in production builds. |
| **Security** | **N-SEC-02** | **Role separation**: privileged dashboard behavior (e.g., “view as”, bulk export) must be gated by **custom claims** and/or server rules—not UI-only checks. |
| **Privacy** | **N-PRIV-01** | Health-related data is **user-scoped**; administrative views must comply with organizational policy and applicable regulations (operational responsibility of the deployer). |
| **Performance** | **N-PERF-01** | Mobile image flows apply **compression and size limits** before inference and upload where implemented. |
| **Performance** | **N-PERF-02** | Dashboard queries use **bounded limits** (e.g., capped list sizes) to keep UI responsive. |
| **Reliability** | **N-REL-01** | Clients handle **offline / error** states with user-visible feedback and safe retries where appropriate. |
| **Maintainability** | **N-MAIN-01** | Shared Firestore shapes are **parsed and normalized** in one place on the dashboard (`firestore/schema.ts`) to tolerate legacy field names. |
| **Usability** | **N-UX-01** | Dashboard presents **tabular** views with formatting helpers (dates, thumbnails, truncation) for long content. |
| **Operability** | **N-OPS-01** | Repository provides scripts for **deploy** (e.g., hosting, indexes, rules) and **admin grant** flows where defined in `Dashboard/package.json`. |

---

## 3. Use case diagram

**Actors:** **Patient** (mobile), **Dashboard User** (staff browser session), **Dashboard Admin** (staff with `dashboardAdmin` custom claim). External systems: **Firebase**, **Prediction API**, **Assistant API**.

```mermaid
flowchart TB
  Patient((Patient))
  Staff((Dashboard User))
  Admin((Dashboard Admin))

  subgraph Boundary["ColonCareFi system boundary"]
    subgraph Mobile_UC["Flutter — patient"]
      UC1([Authenticate])
      UC2([Manage profile])
      UC3([Medicine reminders & adherence])
      UC4([Colon image prediction])
      UC5([Health checks & BMI])
      UC6([AI assistant chat])
    end

    subgraph Web_UC["React — dashboard"]
      UC7([Sign in to dashboard])
      UC8([View patient record])
      UC9([Browse people directory])
      UC10([View as selected patient])
      UC11([Export dataset])
    end
  end

  Firebase[(Firebase Auth / Firestore / Storage)]
  PredAPI[(Prediction API)]
  AssistAPI[(Assistant API)]

  Patient --> UC1
  Patient --> UC2
  Patient --> UC3
  Patient --> UC4
  Patient --> UC5
  Patient --> UC6

  Staff --> UC7
  Staff --> UC8
  Admin --> UC7
  Admin --> UC9
  Admin --> UC10
  Admin --> UC11

  UC1 --> Firebase
  UC2 --> Firebase
  UC3 --> Firebase
  UC4 --> Firebase
  UC4 --> PredAPI
  UC5 --> Firebase
  UC6 --> AssistAPI

  UC7 --> Firebase
  UC8 --> Firebase
  UC9 --> Firebase
  UC10 --> Firebase
  UC11 --> Firebase
```

---

## 4. Class diagram

The diagram blends **domain entities** (aligned with Firestore documents and dashboard parsers) and **key presentation modules** on the web client. It is illustrative, not exhaustive.

```mermaid
classDiagram
  class UserEntity {
    +string email
    +string displayName
    +number colonHealthScore
  }

  class MedicineReminderEntity {
    +string medicineName
    +string dosage
    +string frequency
  }

  class MedicineTakenStatusEntity {
    +string medicineName
    +string status
    +Timestamp takenAt
  }

  class PredictionEntity {
    +string predictionType
    +string value
    +number confidenceScore
    +string imageRaw
  }

  class PredictionResult {
    +string prediction
    +number probability
    +boolean is_ood
    +number distance
    +string details
  }

  class PredictionDoc {
    +string id
    +string userId
    +string image
    +PredictionResult result
  }

  UserEntity "1" --> "*" PredictionEntity : owns
  UserEntity "1" --> "*" MedicineReminderEntity : schedules
  UserEntity "1" --> "*" MedicineTakenStatusEntity : adherence

  PredictionDoc --> PredictionResult
  PredictionEntity <-- PredictionDoc : mapped by

  class App {
    +render()
  }

  class AuthProvider {
    +signIn()
    +signOut()
  }

  class CollectionsDashboard {
    +tabs
    +effectiveUid
  }

  class ExportDatasetToolbar {
    +downloadExcelDataset()
    +downloadCsvZipDataset()
  }

  App --> AuthProvider
  App --> CollectionsDashboard
  CollectionsDashboard --> ExportDatasetToolbar
```

---

## 5. Sequence diagrams

### 5.1 Dashboard: sign-in and loading the patient record

```mermaid
sequenceDiagram
  actor User as Dashboard User
  participant UI as React App
  participant Auth as Firebase Auth
  participant FS as Cloud Firestore

  User->>UI: Enter email / password
  UI->>Auth: signInWithEmailAndPassword()
  Auth-->>UI: User session + ID token
  UI->>UI: onAuthStateChanged → user set
  UI->>UI: Optional: read dashboardAdmin claim
  UI->>FS: Query collections for effective UID (user-scoped)
  FS-->>UI: Documents / snapshots
  UI-->>User: Render patient record tables
```

### 5.2 Mobile: image prediction and persistence (high level)

```mermaid
sequenceDiagram
  actor Patient
  participant App as Flutter App
  participant API as Prediction API
  participant FS as Cloud Firestore

  Patient->>App: Select / capture image
  App->>App: Encode / compress
  App->>API: Inference request
  API-->>App: prediction, probability, OOD, metrics
  App->>FS: Write Prediction document (+ image field as designed)
  FS-->>App: Ack
  App-->>Patient: Show result and history
```

### 5.3 Dashboard admin: view-as context and export

```mermaid
sequenceDiagram
  actor Admin as Dashboard Admin
  participant Dash as CollectionsDashboard
  participant FS as Cloud Firestore
  participant Exp as ExportDatasetToolbar

  Admin->>Dash: Select patient UID ("view as")
  Dash->>FS: Load profile + related collections for effective UID
  FS-->>Dash: Data for selected patient
  Admin->>Exp: Trigger export (Excel / ZIP CSV)
  Exp->>FS: Optional bulk fetch for admin export helpers
  FS-->>Exp: Documents
  Exp-->>Admin: File download
```

---

## 6. Front end

ColonCareFi ships **two** front-end applications that share the Firebase backend.

### 6.1 Flutter mobile app (`App/`)

| Topic | Detail |
|--------|--------|
| **Role** | Primary **patient-facing** experience: authentication, home, medicine, predictions, chatbot, BMI, health checks, profile. |
| **Architecture** | **Clean Architecture** with feature modules, **Bloc/Cubit** state management, **GetIt** for DI (see [`App/README.md`](App/README.md)). |
| **Platforms** | **Android** and **iOS**; Firebase configured per platform. |
| **Entry** | `lib/main.dart` and feature folders under `lib/features/`. |

### 6.2 React care dashboard (`Dashboard/`)

| Topic | Detail |
|--------|--------|
| **Role** | **Operational / clinical support** UI to inspect Firestore-backed records, with **admin** affordances (directory, view-as, export). |
| **Stack** | **React 19**, **TypeScript**, **Vite**, **Firebase JS SDK** (`auth`, `firestore`). |
| **Key UI** | `App.tsx` (shell, setup gate, login vs dashboard), `LoginForm.tsx`, `CollectionsDashboard.tsx` (tabs: **Patient record**, **People directory**), `ExportDatasetToolbar.tsx`. |
| **Data layer** | Typed parsers and entities in `src/firestore/schema.ts`; hooks such as `useFirestoreQuery`, `useUserDocument`, `useDashboardAdminClaim`, `useFirestoreUsersList`. |
| **Exports** | `src/utils/exportDataset.ts` (Excel / ZIP CSV), `fetchBulkExportDocs.ts` for admin bulk reads. |

### 6.3 Configuration (dashboard)

Copy `Dashboard/.env.example` to `Dashboard/.env` and set Firebase web app variables so `isFirebaseConfigured` succeeds and the app can initialize Auth and Firestore.

---

## 7. Repository layout

| Path | Purpose |
|------|---------|
| `App/` | Flutter mobile application and platform Firebase config. |
| `Dashboard/` | Vite React dashboard, Firestore indexes, hosting config, admin scripts. |

---

## 8. Getting started

**Mobile (Flutter)**

```bash
cd App
flutter pub get
flutter run
```

Use the Firebase setup steps in [`App/README.md`](App/README.md) (`google-services.json`, `GoogleService-Info.plist`, etc.).

**Dashboard (web)**

```bash
cd Dashboard
npm install
cp .env.example .env
# Edit .env with your Firebase web keys
npm run dev
```

For production builds and Firebase deploy helpers, see `scripts` in `Dashboard/package.json`.

---

## Document control

| Item | Value |
|------|--------|
| **Repository** | ColonCareFi |
| **Last updated** | April 2026 |
| **PDF edition** | [`README.pdf`](README.pdf) (same content and diagrams as this file) |

This README is intended for **stakeholders and engineers** describing scope and structure. For exhaustive mobile internals, defer to [`App/README.md`](App/README.md).

### Regenerating `README.pdf`

Diagrams are rendered from the Markdown **mermaid** fenced code blocks into PNG, then **Pandoc** builds embedded HTML and **Google Chrome** (headless) prints **`README.pdf`** at the repository root. Requires **Node.js**, **Pandoc**, and **Chrome** (or set `CHROME_PATH` to your Chromium executable).

```bash
cd tools/readme-pdf
npm install
npm run pdf
```

Committed artifacts used for the PDF figures: [`docs/readme-pdf-assets/`](docs/readme-pdf-assets/) (PNG exports of each diagram).
