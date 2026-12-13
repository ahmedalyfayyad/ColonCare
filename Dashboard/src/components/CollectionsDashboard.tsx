import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react'
import { createPortal } from 'react-dom'
import type { User } from 'firebase/auth'
import {
  COLLECTIONS,
  medicineLegacyAsEntity,
  parseMedicineDoc,
  parseMedicineReminderDoc,
  parseMedicineTakenStatusDoc,
  parsePredictionDoc,
  predictionAsEntity,
  reminderAsEntity,
  takenStatusAsEntity,
  type MedicineDoc,
  type MedicineReminderDoc,
  type PredictionDoc,
  parseUserDoc,
} from '../firestore/schema'
import {
  formatDateOnly,
  formatTimestamp,
  imageDataUrl,
  truncateMiddle,
} from '../firestore/format'
import { useFirestoreQuery } from '../hooks/useFirestoreQuery'
import {
  useMedicineTakenStatusesQuery,
  type TakenStatusQueryState,
} from '../hooks/useMedicineTakenStatusesQuery'
import { useUserDocument } from '../hooks/useUserDocument'
import { useDashboardAdminClaim } from '../hooks/useDashboardAdminClaim'
import { useFirestoreUsersList } from '../hooks/useFirestoreUsersList'
import type { UserDocState } from '../hooks/useUserDocument'
import type { QueryState } from '../hooks/useFirestoreQuery'
import { ExportDatasetToolbar } from './ExportDatasetToolbar'
import './CollectionsDashboard.css'

const VIEW_AS_STORAGE_KEY = 'coloncarefi-dashboard-view-as-uid'

function readStoredViewAsUid(): string {
  try {
    return localStorage.getItem(VIEW_AS_STORAGE_KEY) ?? ''
  } catch {
    return ''
  }
}

type TabId = 'dashboard' | 'people'

const MAIN_TABS: { id: TabId; label: string }[] = [
  { id: 'dashboard', label: 'Patient record' },
  { id: 'people', label: 'People directory' },
]

const DASH_LIMIT = 200

export function CollectionsDashboard({ authUser }: { authUser: User }) {
  const [tab, setTab] = useState<TabId>('dashboard')
  const { isDashboardAdmin, claimsLoading } = useDashboardAdminClaim(authUser)
  const [viewAsUid, setViewAsUid] = useState(readStoredViewAsUid)

  const persistViewAs = useCallback((value: string) => {
    setViewAsUid(value)
    try {
      if (value.trim()) {
        localStorage.setItem(VIEW_AS_STORAGE_KEY, value.trim())
      } else {
        localStorage.removeItem(VIEW_AS_STORAGE_KEY)
      }
    } catch {
      /* ignore */
    }
  }, [])

  const effectiveUid =
    isDashboardAdmin && viewAsUid.trim() ? viewAsUid.trim() : authUser.uid

  const { users: directoryUsers, loading: directoryLoading, error: directoryError } =
    useFirestoreUsersList(isDashboardAdmin && !claimsLoading)

  const mergedDirectoryUsers = useMemo(() => {
    const map = new Map(directoryUsers.map((u) => [u.id, u]))
    if (!map.has(authUser.uid)) {
      map.set(
        authUser.uid,
        parseUserDoc(authUser.uid, {
          email: authUser.email ?? '',
          uid: authUser.uid,
          displayName: authUser.displayName?.trim() || '',
        })
      )
    }
    return [...map.values()].sort((a, b) => {
      const ae = (a.email || a.displayName || a.id).toLowerCase()
      const be = (b.email || b.displayName || b.id).toLowerCase()
      return ae.localeCompare(be)
    })
  }, [directoryUsers, authUser.uid, authUser.email, authUser.displayName])

  const autoViewAsApplied = useRef(false)
  useEffect(() => {
    if (!isDashboardAdmin || claimsLoading || directoryLoading) return
    if (viewAsUid.trim()) {
      autoViewAsApplied.current = true
      return
    }
    if (autoViewAsApplied.current) return
    const others = directoryUsers.filter((u) => u.id !== authUser.uid)
    if (others.length === 0) return
    autoViewAsApplied.current = true
    queueMicrotask(() => persistViewAs(others[0].id))
  }, [
    isDashboardAdmin,
    claimsLoading,
    directoryLoading,
    directoryUsers,
    viewAsUid,
    authUser.uid,
    persistViewAs,
  ])

  const profile = useUserDocument(effectiveUid, {
    ensureIfMissing: effectiveUid === authUser.uid,
  })
  const predictions = useFirestoreQuery<PredictionDoc>(
    COLLECTIONS.predictions,
    parsePredictionDoc,
    'createdAt',
    { userId: effectiveUid, limitN: DASH_LIMIT }
  )
  const medicines = useFirestoreQuery<MedicineDoc>(
    COLLECTIONS.medicines,
    parseMedicineDoc,
    'updatedAt',
    { userId: effectiveUid, limitN: DASH_LIMIT }
  )
  const taken = useMedicineTakenStatusesQuery(
    effectiveUid,
    parseMedicineTakenStatusDoc,
    DASH_LIMIT
  )
  const reminders = useFirestoreQuery<MedicineReminderDoc>(
    COLLECTIONS.medicineReminders,
    parseMedicineReminderDoc,
    'createdAt',
    { userId: effectiveUid, limitN: DASH_LIMIT }
  )

  const emptyPredictions = (() => {
    if (!isDashboardAdmin) {
      return 'No predictions yet for this account. Run an analysis in the ColonCareFi app, or sign in with the same account you use on your phone.'
    }
    if (!viewAsUid.trim()) {
      return 'No predictions for this login. Choose someone under People, or enter their user ID above.'
    }
    return 'No predictions recorded for this person.'
  })()

  const emptyMedicines =
    'No legacy medicine entries. Current schedules usually appear under Reminders.'

  const emptyTakenMsg = `No dosing history for this person yet. Entries appear when doses are logged in the app.`

  const emptyRemindersMsg = `No reminder schedules for this person. Add them in the mobile app while signed in as this user.`

  const selectPerson = useCallback(
    (uid: string) => {
      persistViewAs(uid)
      setTab('dashboard')
    },
    [persistViewAs]
  )

  return (
    <section className="collections-dash" aria-label="Clinical data">
      {claimsLoading ? (
        <p className="collections-meta collections-meta--quiet">…</p>
      ) : null}

      <div className="dashboard-layout">
        <aside className="dashboard-sidebar" aria-label="Scope and people">
          <nav className="sidebar-main-tabs" role="tablist" aria-label="Main views">
            {MAIN_TABS.map((t) => (
              <button
                key={t.id}
                type="button"
                role="tab"
                aria-selected={tab === t.id}
                className={tab === t.id ? 'is-active' : ''}
                onClick={() => setTab(t.id)}
              >
                {t.label}
              </button>
            ))}
          </nav>

          <div
            className={
              isDashboardAdmin
                ? 'scope-card scope-card--sidebar'
                : 'scope-card scope-card--sidebar scope-card--locked'
            }
          >
            <div className="scope-card-header">
              <h2 className="scope-card-title">
                {isDashboardAdmin ? 'View as patient' : 'Your account'}
              </h2>
              {isDashboardAdmin && effectiveUid !== authUser.uid ? (
                <span className="scope-card-badge">Other person</span>
              ) : null}
            </div>
            <label className="scope-field-label">
              User ID
              <input
                type="text"
                className="scope-field-input"
                placeholder={
                  isDashboardAdmin
                    ? 'Paste ID or pick below'
                    : 'Your signed-in account is used'
                }
                value={viewAsUid}
                onChange={(e) => persistViewAs(e.target.value)}
                disabled={!isDashboardAdmin}
                autoComplete="off"
                spellCheck={false}
              />
            </label>
            {isDashboardAdmin ? (
              <p className="scope-card-hint">
                Choose someone below or paste a user ID.
                {directoryLoading ? ' Loading directory…' : null}
                {directoryError ? (
                  <span className="inline-error" role="alert">
                    {' '}
                    {directoryError}
                  </span>
                ) : null}
              </p>
            ) : null}
            {!isDashboardAdmin ? (
              <p className="scope-card-hint scope-card-hint--muted">
                To open other people’s records, your account needs administrator access.
                Contact your team lead if you need this.
              </p>
            ) : (
              <p className="scope-card-meta">
                <span className="mono-muted">{truncateMiddle(effectiveUid, 36)}</span>
              </p>
            )}
          </div>

          <div className="sidebar-people-block">
            <h3 className="sidebar-people-heading">People</h3>
            <ul className="sidebar-people-list" aria-label="Quick select person">
              {mergedDirectoryUsers.map((u) => {
                const label =
                  u.email?.trim() ||
                  u.displayName?.trim() ||
                  '(no name)'
                const selected = effectiveUid === u.id
                const isSelf = u.id === authUser.uid
                return (
                  <li key={u.id}>
                    <button
                      type="button"
                      className={
                        selected ? 'sidebar-person is-selected' : 'sidebar-person'
                      }
                      onClick={() => selectPerson(u.id)}
                    >
                      <span className="sidebar-person-label">{label}</span>
                      {isSelf ? (
                        <span className="sidebar-person-badge">You</span>
                      ) : null}
                    </button>
                  </li>
                )
              })}
            </ul>
          </div>
        </aside>

        <div className="dashboard-main">
          {tab === 'dashboard' ? (
            <>
              <header className="dashboard-hero">
                <h2 className="dashboard-title">Patient record</h2>
                <p className="dashboard-subtitle">
                  <span className="dashboard-subtitle-muted">All data for</span>{' '}
                  <span className="overview-uid">{effectiveUid}</span>
                </p>
              </header>

              <DashboardStats
                profile={profile}
                predictions={predictions}
                medicines={medicines}
                taken={taken}
                reminders={reminders}
              />

              <ExportDatasetToolbar
                effectiveUid={effectiveUid}
                isDashboardAdmin={isDashboardAdmin}
                claimsLoading={claimsLoading}
                profile={profile}
                predictions={predictions.rows}
                medicines={medicines.rows}
                taken={taken.rows}
                reminders={reminders.rows}
                peopleDirectory={mergedDirectoryUsers}
              />

              <nav className="dash-jump-nav" aria-label="Jump to section">
                <a href="#section-profile">Profile</a>
                <a href="#section-predictions">Predictions</a>
                <a href="#section-medicines">Medicines</a>
                <a href="#section-dosing">Dosing log</a>
                <a href="#section-reminders">Reminders</a>
              </nav>

              <FirestoreAllDataOverview
                profile={profile}
                predictions={predictions}
                medicines={medicines}
                taken={taken}
                reminders={reminders}
                emptyPredictions={emptyPredictions}
                emptyMedicines={emptyMedicines}
                emptyTakenMsg={emptyTakenMsg}
                emptyRemindersMsg={emptyRemindersMsg}
              />
            </>
          ) : null}

          {tab === 'people' ? (
            <div className="user-directory">
              <p className="user-directory-intro">
                {isDashboardAdmin ? (
                  <>
                    Full directory — select a row to load that person’s{' '}
                    <strong>patient record</strong> (all sections on one page).
                  </>
                ) : (
                  <>
                    Your account appears below. Select the row to focus your record, then open{' '}
                    <strong>Patient record</strong>.
                  </>
                )}
              </p>
              <div className="table-wrap">
                <table
                  className="data-table user-directory-table"
                  aria-label="People"
                >
                  <thead>
                    <tr>
                      <th scope="col">User</th>
                      <th scope="col">Document ID / Auth UID</th>
                      <th scope="col">Score</th>
                      <th scope="col" className="user-directory-col-action">
                        Open
                      </th>
                    </tr>
                  </thead>
                  <tbody>
                    {mergedDirectoryUsers.map((u) => {
                      const isSelf = u.id === authUser.uid
                      const label =
                        u.email?.trim() ||
                        u.displayName?.trim() ||
                        '(no name or email in profile)'
                      const selected = effectiveUid === u.id
                      return (
                        <tr
                          key={u.id}
                          className={
                            selected
                              ? 'user-directory-row is-selected'
                              : 'user-directory-row'
                          }
                          onClick={() => selectPerson(u.id)}
                          onKeyDown={(e) => {
                            if (e.key === 'Enter' || e.key === ' ') {
                              e.preventDefault()
                              selectPerson(u.id)
                            }
                          }}
                          tabIndex={0}
                          aria-selected={selected}
                        >
                          <td>
                            <span className="user-directory-label">{label}</span>
                            {isSelf ? (
                              <span className="user-directory-badge">This login</span>
                            ) : null}
                          </td>
                          <td className="mono user-directory-uid">{u.id}</td>
                          <td>{u.colonHealthScore ?? '—'}</td>
                          <td className="user-directory-action">
                            {selected ? 'Selected' : 'Open record →'}
                          </td>
                        </tr>
                      )
                    })}
                  </tbody>
                </table>
              </div>
            </div>
          ) : null}
        </div>
      </div>
    </section>
  )
}

function DashboardStats({
  profile,
  predictions,
  medicines,
  taken,
  reminders,
}: {
  profile: UserDocState
  predictions: QueryState<PredictionDoc>
  medicines: QueryState<MedicineDoc>
  taken: TakenStatusQueryState
  reminders: QueryState<MedicineReminderDoc>
}) {
  const loading =
    profile.loading ||
    predictions.loading ||
    medicines.loading ||
    taken.loading ||
    reminders.loading

  return (
    <div className="dashboard-stats" aria-label="Record summary">
      <div className="stat-card">
        <span className="stat-label">Profile</span>
        <span className="stat-value">{loading ? '…' : profile.row ? 'Saved' : '—'}</span>
      </div>
      <div className="stat-card stat-card--accent">
        <span className="stat-label">Predictions</span>
        <span className="stat-value">{loading ? '…' : predictions.rows.length}</span>
      </div>
      <div className="stat-card">
        <span className="stat-label">Medicines (legacy)</span>
        <span className="stat-value">{loading ? '…' : medicines.rows.length}</span>
      </div>
      <div className="stat-card">
        <span className="stat-label">Dosing entries</span>
        <span className="stat-value">{loading ? '…' : taken.rows.length}</span>
      </div>
      <div className="stat-card">
        <span className="stat-label">Reminders</span>
        <span className="stat-value">{loading ? '…' : reminders.rows.length}</span>
      </div>
    </div>
  )
}

type AllOverviewProps = {
  profile: UserDocState
  predictions: QueryState<PredictionDoc>
  medicines: QueryState<MedicineDoc>
  taken: TakenStatusQueryState
  reminders: QueryState<MedicineReminderDoc>
  emptyPredictions: string
  emptyMedicines: string
  emptyTakenMsg: string
  emptyRemindersMsg: string
}

function UserDocSection({ profile }: { profile: UserDocState }) {
  return (
    <CollectionPanel
      state={{
        loading: profile.loading,
        error: profile.error,
        rows: profile.row ? [profile.row] : [],
      }}
      empty={`No saved profile for this person yet. They may need to sign in to the app once to create their record.`}
    >
      <table className="data-table">
        <thead>
          <tr>
            <th>Doc ID</th>
            <th>Auth uid</th>
            <th>email</th>
            <th>displayName</th>
            <th>photoUrl</th>
            <th>colonHealthScore</th>
            <th>createdAt</th>
            <th>updatedAt</th>
          </tr>
        </thead>
        <tbody>
          {profile.row ? (
            <tr key={profile.row.id}>
              <td className="mono">{truncateMiddle(profile.row.id, 24)}</td>
              <td className="mono">{truncateMiddle(profile.row.uid, 36)}</td>
              <td>{profile.row.email}</td>
              <td>{profile.row.displayName ?? '—'}</td>
              <td className="cell-purpose">{profile.row.photoUrl ?? '—'}</td>
              <td>
                {profile.row.colonHealthScore != null
                  ? profile.row.colonHealthScore
                  : '—'}
              </td>
              <td>{formatTimestamp(profile.row.createdAt)}</td>
              <td>{formatTimestamp(profile.row.updatedAt)}</td>
            </tr>
          ) : null}
        </tbody>
      </table>
    </CollectionPanel>
  )
}

function PredictionDetailModal({
  doc,
  onClose,
}: {
  doc: PredictionDoc
  onClose: () => void
}) {
  const closeRef = useRef<HTMLButtonElement>(null)
  const entity = predictionAsEntity(doc)
  const src = imageDataUrl(entity.imageRaw)
  const res = doc.result

  useEffect(() => {
    const el = closeRef.current
    el?.focus()
  }, [])

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') onClose()
    }
    document.addEventListener('keydown', onKey)
    return () => document.removeEventListener('keydown', onKey)
  }, [onClose])

  return createPortal(
    <div className="prediction-modal-root">
      <button
        type="button"
        className="prediction-modal-backdrop"
        aria-label="Close details"
        onClick={onClose}
      />
      <div
        className="prediction-modal"
        role="dialog"
        aria-modal="true"
        aria-labelledby="prediction-detail-title"
      >
        <header className="prediction-modal-header">
          <h2 id="prediction-detail-title" className="prediction-modal-title">
            Prediction details
          </h2>
          <button
            ref={closeRef}
            type="button"
            className="prediction-modal-close"
            aria-label="Close"
            onClick={onClose}
          >
            ×
          </button>
        </header>
        <div className="prediction-modal-body">
          {src ? (
            <div className="prediction-modal-image-wrap">
              <img
                src={src}
                alt="Image used for this analysis"
                className="prediction-modal-image"
              />
            </div>
          ) : null}
          <dl className="prediction-detail-grid">
            <dt>Date</dt>
            <dd>{formatDateOnly(entity.predictionDate)}</dd>
            <dt>Type</dt>
            <dd>{entity.predictionType || '—'}</dd>
            <dt className="prediction-detail-span">Summary</dt>
            <dd className="prediction-detail-span">{entity.value || '—'}</dd>
            <dt>Model confidence</dt>
            <dd>
              {entity.confidenceScore != null
                ? entity.confidenceScore <= 1
                  ? `${(entity.confidenceScore * 100).toFixed(2)}% (${entity.confidenceScore.toFixed(4)})`
                  : String(entity.confidenceScore)
                : '—'}
            </dd>
            <dt className="prediction-detail-span">Details</dt>
            <dd className="prediction-detail-span">
              {entity.details?.trim() ? entity.details : '—'}
            </dd>
            <dt>Out of distribution</dt>
            <dd>{res.is_ood ? 'Yes' : 'No'}</dd>
            <dt>Distance</dt>
            <dd>{Number.isFinite(res.distance) ? String(res.distance) : '—'}</dd>
            <dt>Model label</dt>
            <dd>{res.prediction || '—'}</dd>
            <dt>Record ID</dt>
            <dd className="mono">{doc.id}</dd>
            <dt>User ID</dt>
            <dd className="mono">{doc.userId || '—'}</dd>
            <dt>Created</dt>
            <dd>{formatTimestamp(entity.createdAt)}</dd>
            <dt>Updated</dt>
            <dd>{formatTimestamp(entity.updatedAt)}</dd>
          </dl>
        </div>
      </div>
    </div>,
    document.body
  )
}

function PredictionsSection({
  predictions,
  empty,
}: {
  predictions: QueryState<PredictionDoc>
  empty: string
}) {
  const [detailDoc, setDetailDoc] = useState<PredictionDoc | null>(null)
  const closeDetail = useCallback(() => setDetailDoc(null), [])

  return (
    <>
      <CollectionPanel state={predictions} empty={empty}>
        <table className="data-table predictions-table">
          <thead>
            <tr>
              <th>Image</th>
              <th>Date</th>
              <th>Type</th>
              <th>Summary</th>
              <th>Confidence</th>
              <th>Details</th>
              <th>User ID</th>
              <th>Created</th>
              <th>Updated</th>
            </tr>
          </thead>
          <tbody>
            {predictions.rows.map((r) => {
              const e = predictionAsEntity(r)
              const src = imageDataUrl(e.imageRaw)
              const open = () => setDetailDoc(r)
              return (
                <tr
                  key={r.id}
                  className="pred-row"
                  onClick={open}
                  onKeyDown={(ev) => {
                    if (ev.key === 'Enter' || ev.key === ' ') {
                      ev.preventDefault()
                      open()
                    }
                  }}
                  tabIndex={0}
                  title="View full details"
                >
                  <td className="cell-thumb">
                    {src ? (
                      <img
                        src={src}
                        alt=""
                        className="pred-thumb"
                        loading="lazy"
                      />
                    ) : (
                      '—'
                    )}
                  </td>
                  <td>{formatDateOnly(e.predictionDate)}</td>
                  <td>{e.predictionType}</td>
                  <td className="cell-purpose">{e.value}</td>
                  <td>
                    {e.confidenceScore != null
                      ? e.confidenceScore.toFixed(4)
                      : '—'}
                  </td>
                  <td className="cell-purpose">{e.details ?? '—'}</td>
                  <td className="mono">{truncateMiddle(r.userId, 28)}</td>
                  <td>{formatTimestamp(e.createdAt)}</td>
                  <td>{formatTimestamp(e.updatedAt)}</td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </CollectionPanel>
      {detailDoc ? (
        <PredictionDetailModal doc={detailDoc} onClose={closeDetail} />
      ) : null}
    </>
  )
}

function MedicinesSection({
  medicines,
  empty,
}: {
  medicines: QueryState<MedicineDoc>
  empty: string
}) {
  return (
    <CollectionPanel state={medicines} empty={empty}>
      <table className="data-table">
        <thead>
          <tr>
            <th>medicineName</th>
            <th>dosage</th>
            <th>frequency</th>
            <th>startTime</th>
            <th>notes</th>
            <th>userId</th>
            <th>createdAt</th>
            <th>updatedAt</th>
          </tr>
        </thead>
        <tbody>
          {medicines.rows.map((r) => {
            const m = medicineLegacyAsEntity(r)
            return (
              <tr key={r.id}>
                <td>{m.medicineName}</td>
                <td>{m.dosage}</td>
                <td>{m.frequency}</td>
                <td>{formatTimestamp(m.startTime)}</td>
                <td className="cell-purpose">{m.notes ?? '—'}</td>
                <td className="mono">{truncateMiddle(r.userId, 28)}</td>
                <td>{formatTimestamp(m.createdAt)}</td>
                <td>{formatTimestamp(m.updatedAt)}</td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </CollectionPanel>
  )
}

function TakenStatusSection({
  taken,
  empty,
}: {
  taken: TakenStatusQueryState
  empty: string
}) {
  return (
    <CollectionPanel state={taken} empty={empty}>
      <table className="data-table">
        <thead>
          <tr>
            <th>medicineReminder</th>
            <th>medicineName</th>
            <th>takenAt</th>
            <th>status</th>
            <th>userId</th>
            <th>createdAt</th>
            <th>updatedAt</th>
          </tr>
        </thead>
        <tbody>
          {taken.rows.map((r) => {
            const t = takenStatusAsEntity(r)
            return (
              <tr key={r.id}>
                <td className="mono">
                  {truncateMiddle(t.medicineReminderId ?? '', 24)}
                </td>
                <td className="mono">{truncateMiddle(t.medicineName, 20)}</td>
                <td>{formatTimestamp(t.takenAt)}</td>
                <td>{t.status}</td>
                <td className="mono">{truncateMiddle(r.userId, 28)}</td>
                <td>{formatTimestamp(t.createdAt)}</td>
                <td>{formatTimestamp(t.updatedAt)}</td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </CollectionPanel>
  )
}

function RemindersSection({
  reminders,
  empty,
}: {
  reminders: QueryState<MedicineReminderDoc>
  empty: string
}) {
  return (
    <CollectionPanel state={reminders} empty={empty}>
      <table className="data-table">
        <thead>
          <tr>
            <th>medicineName</th>
            <th>dosage</th>
            <th>frequency</th>
            <th>startTime</th>
            <th>notes</th>
            <th>active</th>
            <th>userId</th>
            <th>createdAt</th>
            <th>updatedAt</th>
          </tr>
        </thead>
        <tbody>
          {reminders.rows.map((r) => {
            const m = reminderAsEntity(r)
            return (
              <tr key={r.id}>
                <td>{m.medicineName}</td>
                <td className="mono">{m.dosage}</td>
                <td className="cell-days">{m.frequency}</td>
                <td>{formatTimestamp(m.startTime)}</td>
                <td className="cell-purpose">{m.notes ?? '—'}</td>
                <td>{r.isActive ? 'yes' : 'no'}</td>
                <td className="mono">{truncateMiddle(r.userId, 28)}</td>
                <td>{formatTimestamp(m.createdAt)}</td>
                <td>{formatTimestamp(m.updatedAt)}</td>
              </tr>
            )
          })}
        </tbody>
      </table>
    </CollectionPanel>
  )
}

function FirestoreAllDataOverview({
  profile,
  predictions,
  medicines,
  taken,
  reminders,
  emptyPredictions,
  emptyMedicines,
  emptyTakenMsg,
  emptyRemindersMsg,
}: AllOverviewProps) {
  return (
    <div className="firestore-overview">
      <section
        id="section-profile"
        className="overview-block dash-section-card"
      >
        <h3 className="overview-heading">Profile</h3>
        <UserDocSection profile={profile} />
      </section>
      <section
        id="section-predictions"
        className="overview-block dash-section-card"
      >
        <h3 className="overview-heading">Predictions</h3>
        <PredictionsSection predictions={predictions} empty={emptyPredictions} />
      </section>
      <section
        id="section-medicines"
        className="overview-block dash-section-card"
      >
        <h3 className="overview-heading">Medicines (legacy)</h3>
        <MedicinesSection medicines={medicines} empty={emptyMedicines} />
      </section>
      <section
        id="section-dosing"
        className="overview-block dash-section-card"
      >
        <h3 className="overview-heading">Dosing log</h3>
        <TakenStatusSection taken={taken} empty={emptyTakenMsg} />
      </section>
      <section
        id="section-reminders"
        className="overview-block dash-section-card"
      >
        <h3 className="overview-heading">Reminders</h3>
        <RemindersSection reminders={reminders} empty={emptyRemindersMsg} />
      </section>
    </div>
  )
}

function extractFirestoreConsoleUrl(message: string): string | null {
  const m = message.match(/https:\/\/console\.firebase\.google\.com[^\s"'<>]+/)
  return m ? m[0].replace(/[,;.]+$/, '') : null
}

function FirestoreErrorDetails({ message }: { message: string }) {
  const indexUrl = extractFirestoreConsoleUrl(message)
  const needsIndex =
    /requires an index/i.test(message) ||
    /The query requires an index/i.test(message)
  const permissionDenied =
    /permission/i.test(message) &&
    (/insufficient permissions/i.test(message) ||
      /PERMISSION_DENIED/i.test(message))

  return (
    <div className="error-panel">
      <p className="error-panel-title">This data could not be loaded.</p>
      {needsIndex ? (
        <p className="error-panel-body">
          A database index may need to be created. Your administrator can finish this in
          the Firebase console.
        </p>
      ) : null}
      {permissionDenied ? (
        <p className="error-panel-body">
          You may not have access to this information, or your session needs to be renewed.
          Try signing out and back in. If you should see other people’s records, ask your
          administrator to confirm your access.
        </p>
      ) : null}
      {indexUrl ? (
        <p className="index-link-wrap">
          <a
            className="index-link"
            href={indexUrl}
            target="_blank"
            rel="noopener noreferrer"
          >
            Open console link from error
          </a>
        </p>
      ) : null}
      {!needsIndex && !permissionDenied ? (
        <p className="error-panel-body">
          Check your connection and try again. If this keeps happening, contact support.
        </p>
      ) : null}
      <details className="error-panel-details">
        <summary>Technical details</summary>
        <pre className="error-panel-pre">{message}</pre>
      </details>
    </div>
  )
}

function CollectionPanel({
  state,
  empty,
  children,
}: {
  state: { loading: boolean; error: string | null; rows: unknown[] }
  empty: string
  children: ReactNode
}) {
  if (state.loading) {
    return <p className="collections-meta collections-meta--quiet">Loading…</p>
  }
  if (state.error) {
    return (
      <div className="collections-error">
        <FirestoreErrorDetails message={state.error} />
      </div>
    )
  }
  if (state.rows.length === 0) {
    return <p className="collections-meta">{empty}</p>
  }
  return <div className="table-wrap">{children}</div>
}
