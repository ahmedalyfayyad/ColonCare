import type { Timestamp } from 'firebase/firestore'
import {
  medicineLegacyAsEntity,
  predictionAsEntity,
  reminderAsEntity,
  takenStatusAsEntity,
  type MedicineDoc,
  type MedicineReminderDoc,
  type MedicineTakenStatusDoc,
  type PredictionDoc,
  type UserDoc,
} from '../firestore/schema'
import { BULK_EXPORT_LIMIT } from './fetchBulkExportDocs'

function ts(t?: Timestamp): string {
  if (!t?.toDate) return ''
  try {
    return t.toDate().toISOString()
  } catch {
    return ''
  }
}

function csvEscapeCell(value: unknown): string {
  const s = value === null || value === undefined ? '' : String(value)
  if (/[",\n\r]/.test(s)) return `"${s.replace(/"/g, '""')}"`
  return s
}

export function rowsToCsv(rows: Record<string, unknown>[]): string {
  if (rows.length === 0) return ''
  const keys = Object.keys(rows[0]!)
  const header = keys.map(csvEscapeCell).join(',')
  const lines = rows.map((r) =>
    keys.map((k) => csvEscapeCell(r[k])).join(',')
  )
  return [header, ...lines].join('\r\n')
}

function withBom(s: string): string {
  return `\uFEFF${s}`
}

export function downloadBlob(filename: string, blob: Blob): void {
  const a = document.createElement('a')
  const url = URL.createObjectURL(blob)
  a.href = url
  a.download = filename
  a.rel = 'noopener'
  document.body.appendChild(a)
  a.click()
  a.remove()
  URL.revokeObjectURL(url)
}

/** One row per user profile (Users / Profile sheet). */
export function buildUserProfileRows(users: UserDoc[]): Record<string, unknown>[] {
  return buildPeopleRows(users)
}

export function buildPredictionRows(rows: PredictionDoc[]): Record<string, unknown>[] {
  return rows.map((p) => {
    const e = predictionAsEntity(p)
    return {
      documentId: p.id,
      userId: p.userId,
      predictionType: e.predictionType,
      summaryText: e.value,
      details: e.details ?? '',
      confidenceScore: e.confidenceScore ?? '',
      modelLabel: p.result.prediction,
      modelProbability: p.result.probability,
      modelDistance: p.result.distance,
      isOOD: p.result.is_ood,
      imageBase64LengthChars: p.image.length,
      predictionDate: ts(e.predictionDate),
      createdAt: ts(p.createdAt),
      updatedAt: ts(p.updatedAt),
    }
  })
}

export function buildMedicineRows(rows: MedicineDoc[]): Record<string, unknown>[] {
  return rows.map((r) => {
    const m = medicineLegacyAsEntity(r)
    return {
      documentId: r.id,
      userId: r.userId,
      medicineName: m.medicineName,
      dosage: m.dosage,
      frequency: m.frequency,
      notes: m.notes ?? '',
      startTime: ts(m.startTime),
      createdAt: ts(m.createdAt),
      updatedAt: ts(m.updatedAt),
    }
  })
}

export function buildTakenRows(rows: MedicineTakenStatusDoc[]): Record<string, unknown>[] {
  return rows.map((r) => {
    const e = takenStatusAsEntity(r)
    return {
      documentId: r.id,
      userId: r.userId,
      medicineReminderOrId: e.medicineReminderId ?? '',
      medicineName: e.medicineName,
      taken: r.taken,
      isFirstDoseOfTheDay: r.isFirstDoseOfTheDay,
      takenAt: ts(e.takenAt),
      date: ts(r.date),
      status: e.status,
    }
  })
}

export function buildReminderRows(rows: MedicineReminderDoc[]): Record<string, unknown>[] {
  return rows.map((r) => {
    const m = reminderAsEntity(r)
    return {
      documentId: r.id,
      userId: r.userId,
      medicineName: m.medicineName,
      dosage: m.dosage,
      frequency: m.frequency,
      notes: m.notes ?? '',
      isActive: r.isActive,
      daysOfWeek: r.daysOfWeek.join('; '),
      hourInterval: r.hourInterval,
      firstDoseTime: `${r.firstDoseTime.hour}:${String(r.firstDoseTime.minute).padStart(2, '0')}`,
      firstDoseTimeOfDay: `${r.firstDoseTimeOfDay.hour}:${String(r.firstDoseTimeOfDay.minute).padStart(2, '0')}`,
      timeOfDay: `${r.timeOfDay.hour}:${String(r.timeOfDay.minute).padStart(2, '0')}`,
      purpose: r.purpose,
      startDate: ts(r.startDate),
      endDate: ts(r.endDate),
      lastTakenAt: ts(r.lastTakenAt),
      lastTakenDateTime: ts(r.lastTakenDateTime),
      createdAt: ts(m.createdAt),
      updatedAt: ts(m.updatedAt),
    }
  })
}

export function buildPeopleRows(users: UserDoc[]): Record<string, unknown>[] {
  return users.map((u) => ({
    documentId: u.id,
    uid: u.uid,
    email: u.email,
    displayName: u.displayName ?? '',
    colonHealthScore: u.colonHealthScore ?? '',
    createdAt: ts(u.createdAt),
    updatedAt: ts(u.updatedAt),
  }))
}

async function sheetFromRows(
  XLSX: typeof import('xlsx'),
  rows: Record<string, unknown>[],
  emptyHint?: string
) {
  if (rows.length === 0) {
    return XLSX.utils.aoa_to_sheet([
      ['No rows'],
      [emptyHint ?? 'This sheet is empty.'],
    ])
  }
  return XLSX.utils.json_to_sheet(rows)
}

export type ExportMode = 'single' | 'all_users'

export type DatasetSnapshot = {
  effectiveUid: string
  exportMode: ExportMode
  /** Profile / Users sheet: one row per user (selected patient only in single mode). */
  profileRows: UserDoc[]
  predictions: PredictionDoc[]
  medicines: MedicineDoc[]
  taken: MedicineTakenStatusDoc[]
  reminders: MedicineReminderDoc[]
  /** Full people list for People_directory sheet (single-user export only). */
  peopleDirectory: UserDoc[]
}

function buildExportMeta(snapshot: DatasetSnapshot): Record<string, unknown>[] {
  const base = {
    exportedAt: new Date().toISOString(),
    exportMode: snapshot.exportMode,
    focusedUserId: snapshot.effectiveUid,
    predictionsCount: snapshot.predictions.length,
    medicinesCount: snapshot.medicines.length,
    dosingCount: snapshot.taken.length,
    remindersCount: snapshot.reminders.length,
    profileRowsCount: snapshot.profileRows.length,
  }
  if (snapshot.exportMode === 'all_users') {
    return [
      {
        ...base,
        note: `All users (admin): each prediction/medicine/dosing/reminder row includes userId. Up to ${BULK_EXPORT_LIMIT} documents per collection. Images not included (length only).`,
        peopleDirectorySheet: 'Omitted (same as Profile / Users when exporting all users).',
      },
    ]
  }
  return [
    {
      ...base,
      note: 'Selected patient only. Images not included (length only).',
      peopleDirectoryRows: snapshot.peopleDirectory.length,
    },
  ]
}

function exportFilenameBase(snapshot: DatasetSnapshot): string {
  const day = new Date().toISOString().slice(0, 10)
  if (snapshot.exportMode === 'all_users') {
    return `coloncarefi-export-all-users-${day}`
  }
  const uid = snapshot.effectiveUid
  const short = uid.length > 12 ? `${uid.slice(0, 8)}…` : uid
  return `coloncarefi-export-${short}-${day}`
}

export async function downloadExcelDataset(snapshot: DatasetSnapshot): Promise<void> {
  const XLSX = await import('xlsx')
  const wb = XLSX.utils.book_new()
  XLSX.utils.book_append_sheet(
    wb,
    await sheetFromRows(XLSX, buildExportMeta(snapshot)),
    'Export_info'
  )

  const profileSheetName =
    snapshot.exportMode === 'all_users' ? 'Users' : 'Profile'
  XLSX.utils.book_append_sheet(
    wb,
    await sheetFromRows(
      XLSX,
      buildUserProfileRows(snapshot.profileRows),
      'No user profile rows.'
    ),
    profileSheetName
  )
  XLSX.utils.book_append_sheet(
    wb,
    await sheetFromRows(
      XLSX,
      buildPredictionRows(snapshot.predictions),
      'No prediction rows.'
    ),
    'Predictions'
  )
  XLSX.utils.book_append_sheet(
    wb,
    await sheetFromRows(
      XLSX,
      buildMedicineRows(snapshot.medicines),
      'No legacy medicine rows.'
    ),
    'Medicines_legacy'
  )
  XLSX.utils.book_append_sheet(
    wb,
    await sheetFromRows(
      XLSX,
      buildTakenRows(snapshot.taken),
      'No dosing rows.'
    ),
    'Dosing_log'
  )
  XLSX.utils.book_append_sheet(
    wb,
    await sheetFromRows(
      XLSX,
      buildReminderRows(snapshot.reminders),
      'No reminder rows.'
    ),
    'Reminders'
  )
  if (snapshot.exportMode === 'single') {
    XLSX.utils.book_append_sheet(
      wb,
      await sheetFromRows(
        XLSX,
        buildPeopleRows(snapshot.peopleDirectory),
        'No people in directory.'
      ),
      'People_directory'
    )
  }

  const name = `${exportFilenameBase(snapshot)}.xlsx`
  XLSX.writeFile(wb, name)
}

export async function downloadCsvZipDataset(snapshot: DatasetSnapshot): Promise<void> {
  const { default: JSZip } = await import('jszip')
  const zip = new JSZip()
  const base = exportFilenameBase(snapshot)

  zip.file(
    `${base}_export_info.csv`,
    withBom(rowsToCsv(buildExportMeta(snapshot) as Record<string, unknown>[]))
  )
  const profileCsvName =
    snapshot.exportMode === 'all_users' ? `${base}_users.csv` : `${base}_profile.csv`
  zip.file(
    profileCsvName,
    withBom(rowsToCsv(buildUserProfileRows(snapshot.profileRows)))
  )
  zip.file(
    `${base}_predictions.csv`,
    withBom(rowsToCsv(buildPredictionRows(snapshot.predictions)))
  )
  zip.file(
    `${base}_medicines_legacy.csv`,
    withBom(rowsToCsv(buildMedicineRows(snapshot.medicines)))
  )
  zip.file(`${base}_dosing_log.csv`, withBom(rowsToCsv(buildTakenRows(snapshot.taken))))
  zip.file(
    `${base}_reminders.csv`,
    withBom(rowsToCsv(buildReminderRows(snapshot.reminders)))
  )
  if (snapshot.exportMode === 'single') {
    zip.file(
      `${base}_people_directory.csv`,
      withBom(rowsToCsv(buildPeopleRows(snapshot.peopleDirectory)))
    )
  }

  const blob = await zip.generateAsync({ type: 'blob' })
  downloadBlob(`${base}.zip`, blob)
}
