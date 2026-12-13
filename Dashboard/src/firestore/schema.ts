import type { Timestamp } from 'firebase/firestore'

/**
 * Firestore ↔ product schema alignment (User, MedicineReminder, MedicineTakenStatus,
 * Prediction). Entity types mirror your @table models; parsers map legacy Firestore
 * field names (e.g. title → medicineName, result.prediction → predictionType).
 */

/** Firestore collection IDs */
export const COLLECTIONS = {
  users: 'users',
  predictions: 'predictions',
  medicines: 'medicines',
  medicineTakenStatus: 'medicine_taken_status',
  medicineReminders: 'medicine_reminders',
} as const

/**
 * Resolves owning Auth UID from common Firestore shapes: userId, user_id,
 * or user → DocumentReference (path …/users/{uid} or .id).
 */
export function ownerAuthUidFromDocData(d: Record<string, unknown>): string {
  const a = d.userId
  if (typeof a === 'string' && a.trim()) return a.trim()
  const b = d.user_id
  if (typeof b === 'string' && b.trim()) return b.trim()
  const ref = d.user
  if (ref != null && typeof ref === 'object') {
    const o = ref as Record<string, unknown>
    if (typeof o.id === 'string' && o.id) return o.id
    const path = o.path
    if (typeof path === 'string') {
      const parts = path.split('/').filter(Boolean)
      const u = parts.indexOf('users')
      if (u >= 0 && parts[u + 1]) return parts[u + 1]
    }
  }
  return ''
}

// --- Product / Data Connect style entities (dashboard columns map here) ---

export type UserEntity = {
  email: string
  createdAt?: Timestamp
  updatedAt?: Timestamp
  displayName: string | null
  photoUrl: string | null
  colonHealthScore: number | null
}

export type MedicineReminderEntity = {
  medicineName: string
  dosage: string
  frequency: string
  startTime?: Timestamp
  notes: string | null
  createdAt?: Timestamp
  updatedAt?: Timestamp
}

export type MedicineTakenStatusEntity = {
  medicineReminderId: string | null
  medicineName: string
  takenAt?: Timestamp
  status: string
  createdAt?: Timestamp
  updatedAt?: Timestamp
}

export type PredictionEntity = {
  predictionDate?: Timestamp
  predictionType: string
  value: string
  createdAt?: Timestamp
  updatedAt?: Timestamp
  details: string | null
  confidenceScore: number | null
  /** Raw Firestore image for thumbnail */
  imageRaw: string
}

// --- Firestore document shapes ---

export type UserDoc = UserEntity & {
  id: string
  uid: string
}

export type PredictionResult = {
  details: string
  distance: number
  is_ood: boolean
  prediction: string
  probability: number
}

export type PredictionDoc = {
  id: string
  userId: string
  image: string
  result: PredictionResult
  createdAt?: Timestamp
  updatedAt?: Timestamp
}

export type MedicineDoc = {
  id: string
  userId: string
  title: string
  subtitle: string
  time: string
  dayNumber: number
  isTaken: boolean
  createdAt?: Timestamp
  updatedAt?: Timestamp
}

export type MedicineTakenStatusDocEntity = {
  id: string
  userId: string
  medicineId: string
  /** From Data Connect / richer schema when present */
  medicineName?: string
  taken: boolean
  isFirstDoseOfTheDay: boolean
  date?: Timestamp
  takenAt?: Timestamp
}

export type MedicineTakenStatusDoc = MedicineTakenStatusDocEntity

export type TimeHM = { hour: number; minute: number }

export type MedicineReminderDoc = {
  id: string
  userId: string
  title: string
  purpose: string
  isActive: boolean
  daysOfWeek: string[]
  hourInterval: number
  firstDoseTime: TimeHM
  firstDoseTimeOfDay: TimeHM
  timeOfDay: TimeHM
  startDate?: Timestamp
  endDate?: Timestamp
  createdAt?: Timestamp
  updatedAt?: Timestamp
  lastTakenAt?: Timestamp
  lastTakenDateTime?: Timestamp
}

function asTimeHM(v: unknown): TimeHM {
  if (!v || typeof v !== 'object') return { hour: 0, minute: 0 }
  const o = v as Record<string, unknown>
  return {
    hour: Number(o.hour ?? 0),
    minute: Number(o.minute ?? 0),
  }
}

function hmLabel(t: TimeHM): string {
  return `${String(t.hour).padStart(2, '0')}:${String(t.minute).padStart(2, '0')}`
}

function asPredictionResult(v: unknown): PredictionResult {
  if (!v || typeof v !== 'object') {
    return {
      details: '',
      distance: 0,
      is_ood: false,
      prediction: '',
      probability: 0,
    }
  }
  const o = v as Record<string, unknown>
  return {
    details: String(o.details ?? ''),
    distance: Number(o.distance ?? 0),
    is_ood: Boolean(o.is_ood),
    prediction: String(o.prediction ?? ''),
    probability: Number(o.probability ?? 0),
  }
}

export function parseUserDoc(id: string, d: Record<string, unknown>): UserDoc {
  const display =
    (d.displayName as string) ?? (d.fullName as string) ?? ''
  const email = String(d.email ?? '')
  const score = d.colonHealthScore
  return {
    id,
    uid: String(d.uid ?? ''),
    email,
    displayName: display.trim() || null,
    photoUrl: (d.photoUrl as string)?.trim() || null,
    colonHealthScore:
      typeof score === 'number' && !Number.isNaN(score) ? score : null,
    createdAt: d.createdAt as Timestamp | undefined,
    updatedAt: d.updatedAt as Timestamp | undefined,
  }
}

export function parsePredictionDoc(
  id: string,
  d: Record<string, unknown>
): PredictionDoc {
  return {
    id,
    userId: ownerAuthUidFromDocData(d),
    image: String(d.image ?? ''),
    result: asPredictionResult(d.result),
    createdAt: d.createdAt as Timestamp | undefined,
    updatedAt: d.updatedAt as Timestamp | undefined,
  }
}

export function predictionAsEntity(r: PredictionDoc): PredictionEntity {
  const hasImage = Boolean(r.image?.trim())
  return {
    predictionDate: r.createdAt,
    predictionType: r.result.prediction,
    value: hasImage
      ? `Image (${r.image.length} B base64) · OOD=${r.result.is_ood} · Δ=${r.result.distance}`
      : r.result.prediction,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
    details: r.result.details.trim() || null,
    confidenceScore:
      typeof r.result.probability === 'number' ? r.result.probability : null,
    imageRaw: r.image,
  }
}

export function parseMedicineDoc(
  id: string,
  d: Record<string, unknown>
): MedicineDoc {
  return {
    id,
    userId: ownerAuthUidFromDocData(d),
    title: String(d.title ?? ''),
    subtitle: String(d.subtitle ?? ''),
    time: String(d.time ?? ''),
    dayNumber: Number(d.dayNumber ?? 0),
    isTaken: Boolean(d.isTaken),
    createdAt: d.createdAt as Timestamp | undefined,
    updatedAt: d.updatedAt as Timestamp | undefined,
  }
}

/** Legacy `medicines` collection → MedicineReminder-like columns */
export function medicineLegacyAsEntity(r: MedicineDoc): MedicineReminderEntity {
  const dosage = [r.subtitle?.trim(), r.time?.trim()].filter(Boolean).join(' · ')
  return {
    medicineName: r.title,
    dosage: dosage || '—',
    frequency: r.dayNumber ? `day #${r.dayNumber}` : '—',
    startTime: r.createdAt,
    notes: r.isTaken ? 'marked taken' : null,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
  }
}

function coerceUserIdField(d: Record<string, unknown>): string {
  return ownerAuthUidFromDocData(d)
}

export function parseMedicineTakenStatusDoc(
  id: string,
  d: Record<string, unknown>
): MedicineTakenStatusDoc {
  const mn = d.medicineName
  return {
    id,
    userId: coerceUserIdField(d),
    medicineId: String(d.medicineId ?? ''),
    medicineName: typeof mn === 'string' && mn ? mn : undefined,
    taken: Boolean(d.taken),
    isFirstDoseOfTheDay: Boolean(d.isFirstDoseOfTheDay),
    date: d.date as Timestamp | undefined,
    takenAt: d.takenAt as Timestamp | undefined,
  }
}

export function takenStatusAsEntity(
  r: MedicineTakenStatusDoc
): MedicineTakenStatusEntity {
  const parts = [`taken=${r.taken}`]
  if (r.isFirstDoseOfTheDay) parts.push('firstDoseOfDay')
  return {
    medicineReminderId: r.medicineId || null,
    medicineName: r.medicineName || r.medicineId || '—',
    takenAt: r.takenAt ?? r.date,
    status: parts.join(' · '),
    createdAt: r.date,
    updatedAt: r.takenAt,
  }
}

export function parseMedicineReminderDoc(
  id: string,
  d: Record<string, unknown>
): MedicineReminderDoc {
  const days = d.daysOfWeek
  return {
    id,
    userId: ownerAuthUidFromDocData(d),
    title: String(d.title ?? ''),
    purpose: String(d.purpose ?? ''),
    isActive: Boolean(d.isActive),
    daysOfWeek: Array.isArray(days) ? days.map((x) => String(x)) : [],
    hourInterval: Number(d.hourInterval ?? 0),
    firstDoseTime: asTimeHM(d.firstDoseTime),
    firstDoseTimeOfDay: asTimeHM(d.firstDoseTimeOfDay),
    timeOfDay: asTimeHM(d.timeOfDay),
    startDate: d.startDate as Timestamp | undefined,
    endDate: d.endDate as Timestamp | undefined,
    createdAt: d.createdAt as Timestamp | undefined,
    updatedAt: d.updatedAt as Timestamp | undefined,
    lastTakenAt: d.lastTakenAt as Timestamp | undefined,
    lastTakenDateTime: d.lastTakenDateTime as Timestamp | undefined,
  }
}

export function reminderAsEntity(r: MedicineReminderDoc): MedicineReminderEntity {
  const doseParts = [
    `1st ${hmLabel(r.firstDoseTime)}`,
    `day ${hmLabel(r.firstDoseTimeOfDay)}`,
    `default ${hmLabel(r.timeOfDay)}`,
  ]
  const freqParts = [
    r.daysOfWeek.length ? r.daysOfWeek.join(', ') : '',
    r.hourInterval ? `every ${r.hourInterval}h` : '',
  ].filter(Boolean)
  return {
    medicineName: r.title,
    dosage: doseParts.join(' · '),
    frequency: freqParts.join(' · ') || '—',
    startTime: r.startDate,
    notes: r.purpose.trim() || null,
    createdAt: r.createdAt,
    updatedAt: r.updatedAt,
  }
}
