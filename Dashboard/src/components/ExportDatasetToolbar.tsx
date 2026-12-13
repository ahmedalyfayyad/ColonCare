import { useMemo, useState } from 'react'
import type {
  MedicineDoc,
  MedicineReminderDoc,
  MedicineTakenStatusDoc,
  PredictionDoc,
  UserDoc,
} from '../firestore/schema'
import type { UserDocState } from '../hooks/useUserDocument'
import {
  downloadCsvZipDataset,
  downloadExcelDataset,
  type DatasetSnapshot,
} from '../utils/exportDataset'
import { fetchAllDocsForAdminExport } from '../utils/fetchBulkExportDocs'

type Props = {
  effectiveUid: string
  isDashboardAdmin: boolean
  claimsLoading: boolean
  profile: UserDocState
  predictions: PredictionDoc[]
  medicines: MedicineDoc[]
  taken: MedicineTakenStatusDoc[]
  reminders: MedicineReminderDoc[]
  peopleDirectory: UserDoc[]
  disabled?: boolean
}

function buildSingleUserSnapshot(
  effectiveUid: string,
  profile: UserDocState,
  predictions: PredictionDoc[],
  medicines: MedicineDoc[],
  taken: MedicineTakenStatusDoc[],
  reminders: MedicineReminderDoc[],
  peopleDirectory: UserDoc[]
): DatasetSnapshot {
  return {
    effectiveUid,
    exportMode: 'single',
    profileRows: profile.row ? [profile.row] : [],
    predictions,
    medicines,
    taken,
    reminders,
    peopleDirectory,
  }
}

export function ExportDatasetToolbar({
  effectiveUid,
  isDashboardAdmin,
  claimsLoading,
  profile,
  predictions,
  medicines,
  taken,
  reminders,
  peopleDirectory,
  disabled,
}: Props) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const singleSnapshot = useMemo<DatasetSnapshot>(
    () =>
      buildSingleUserSnapshot(
        effectiveUid,
        profile,
        predictions,
        medicines,
        taken,
        reminders,
        peopleDirectory
      ),
    [
      effectiveUid,
      profile,
      predictions,
      medicines,
      taken,
      reminders,
      peopleDirectory,
    ]
  )

  const runExport = async (
    fn: (snapshot: DatasetSnapshot) => Promise<void>
  ) => {
    setError(null)
    setBusy(true)
    try {
      if (isDashboardAdmin && !claimsLoading) {
        const bulk = await fetchAllDocsForAdminExport()
        const allUsersSnapshot: DatasetSnapshot = {
          effectiveUid,
          exportMode: 'all_users',
          profileRows: peopleDirectory,
          predictions: bulk.predictions,
          medicines: bulk.medicines,
          taken: bulk.taken,
          reminders: bulk.reminders,
          peopleDirectory,
        }
        await fn(allUsersSnapshot)
      } else {
        await fn(singleSnapshot)
      }
    } catch (e) {
      const msg =
        e instanceof Error ? e.message : 'Export failed. Try again or check permissions.'
      setError(msg)
    } finally {
      setBusy(false)
    }
  }

  const onExcel = () => runExport(downloadExcelDataset)
  const onCsvZip = () => runExport(downloadCsvZipDataset)

  const isDisabled = disabled || busy || claimsLoading

  return (
    <div className="export-toolbar" role="group" aria-label="Export dataset">
      <span className="export-toolbar-label">Export for datasets</span>
      <div className="export-toolbar-actions">
        <button
          type="button"
          className="export-btn export-btn--primary"
          onClick={() => void onExcel()}
          disabled={isDisabled}
        >
          {busy ? 'Working…' : 'Excel (.xlsx)'}
        </button>
        <button
          type="button"
          className="export-btn"
          onClick={() => void onCsvZip()}
          disabled={isDisabled}
        >
          {busy ? 'Working…' : 'CSV (zip)'}
        </button>
      </div>
      <p className="export-toolbar-hint">
        {isDashboardAdmin && !claimsLoading ? (
          <>
            <strong>Admin:</strong> downloads include <strong>every user’s</strong> predictions,
            medicines, dosing, and reminders (each row has <code>userId</code>), plus all user
            profiles, up to the per-collection limit in Export_info.
          </>
        ) : (
          <>
            Exports data for the <strong>selected patient</strong> only (same as on screen).
            People directory is included as a separate table when you have access.
          </>
        )}{' '}
        Prediction images are not embedded (length only).
      </p>
      {error ? (
        <p className="export-toolbar-error" role="alert">
          {error}
        </p>
      ) : null}
    </div>
  )
}
