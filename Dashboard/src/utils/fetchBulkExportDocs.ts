import { collection, getDocs, limit, query } from 'firebase/firestore'
import {
  COLLECTIONS,
  parseMedicineDoc,
  parseMedicineReminderDoc,
  parseMedicineTakenStatusDoc,
  parsePredictionDoc,
  type MedicineDoc,
  type MedicineReminderDoc,
  type MedicineTakenStatusDoc,
  type PredictionDoc,
} from '../firestore/schema'
import { getDb, isFirebaseConfigured } from '../firebase'

/** Max documents per collection for admin “all users” export (Firestore reads). */
export const BULK_EXPORT_LIMIT = 3000

/**
 * Fetches up to {@link BULK_EXPORT_LIMIT} documents per collection (no user filter).
 * Intended for dashboard admins only; rules must allow these reads.
 */
export async function fetchAllDocsForAdminExport(): Promise<{
  predictions: PredictionDoc[]
  medicines: MedicineDoc[]
  taken: MedicineTakenStatusDoc[]
  reminders: MedicineReminderDoc[]
}> {
  if (!isFirebaseConfigured) {
    throw new Error('Firebase is not configured')
  }
  const db = getDb()
  const capped = (path: string) =>
    query(collection(db, path), limit(BULK_EXPORT_LIMIT))

  const [snapP, snapM, snapT, snapR] = await Promise.all([
    getDocs(capped(COLLECTIONS.predictions)),
    getDocs(capped(COLLECTIONS.medicines)),
    getDocs(capped(COLLECTIONS.medicineTakenStatus)),
    getDocs(capped(COLLECTIONS.medicineReminders)),
  ])

  return {
    predictions: snapP.docs.map((d) =>
      parsePredictionDoc(d.id, d.data() as Record<string, unknown>)
    ),
    medicines: snapM.docs.map((d) =>
      parseMedicineDoc(d.id, d.data() as Record<string, unknown>)
    ),
    taken: snapT.docs.map((d) =>
      parseMedicineTakenStatusDoc(d.id, d.data() as Record<string, unknown>)
    ),
    reminders: snapR.docs.map((d) =>
      parseMedicineReminderDoc(d.id, d.data() as Record<string, unknown>)
    ),
  }
}
