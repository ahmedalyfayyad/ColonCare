import { useEffect, useRef, useState } from 'react'
import {
  collection,
  doc,
  limit,
  onSnapshot,
  query,
  where,
  type FirestoreError,
  type QuerySnapshot,
} from 'firebase/firestore'
import { COLLECTIONS } from '../firestore/schema'
import type { MedicineTakenStatusDoc } from '../firestore/schema'
import { getDb, isFirebaseConfigured } from '../firebase'

export type TakenStatusQueryState = {
  rows: MedicineTakenStatusDoc[]
  loading: boolean
  error: string | null
}

function sortTakenRows(rows: MedicineTakenStatusDoc[]): MedicineTakenStatusDoc[] {
  return [...rows].sort((a, b) => {
    const ma = a.date?.toMillis?.() ?? a.takenAt?.toMillis?.() ?? 0
    const mb = b.date?.toMillis?.() ?? b.takenAt?.toMillis?.() ?? 0
    return mb - ma
  })
}

function ingestSnapshot(
  snap: QuerySnapshot,
  mapDoc: (id: string, data: Record<string, unknown>) => MedicineTakenStatusDoc,
  target: Map<string, MedicineTakenStatusDoc>
) {
  target.clear()
  for (const d of snap.docs) {
    target.set(d.id, mapDoc(d.id, d.data() as Record<string, unknown>))
  }
}

function mergeMaps(
  a: Map<string, MedicineTakenStatusDoc>,
  b: Map<string, MedicineTakenStatusDoc>,
  c: Map<string, MedicineTakenStatusDoc>
): MedicineTakenStatusDoc[] {
  const out = new Map<string, MedicineTakenStatusDoc>([...a, ...b, ...c])
  return sortTakenRows(Array.from(out.values()))
}

/**
 * Merges `medicine_taken_status` where owner is identified by userId, user_id,
 * or user → users/{uid}.
 */
export function useMedicineTakenStatusesQuery(
  userId: string | null,
  mapDoc: (id: string, data: Record<string, unknown>) => MedicineTakenStatusDoc,
  limitN = 100
): TakenStatusQueryState {
  const [rows, setRows] = useState<MedicineTakenStatusDoc[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const mapRef = useRef(mapDoc)

  useEffect(() => {
    mapRef.current = mapDoc
  }, [mapDoc])

  useEffect(() => {
    if (!isFirebaseConfigured || !userId?.trim()) {
      queueMicrotask(() => {
        setRows([])
        setLoading(false)
        setError(null)
      })
      return
    }

    const uid = userId.trim()
    const byUserId = new Map<string, MedicineTakenStatusDoc>()
    const byUserIdSnake = new Map<string, MedicineTakenStatusDoc>()
    const byUserRef = new Map<string, MedicineTakenStatusDoc>()

    const publish = () => {
      setRows(mergeMaps(byUserId, byUserIdSnake, byUserRef))
      setLoading(false)
    }

    const db = getDb()
    const col = collection(db, COLLECTIONS.medicineTakenStatus)
    const userRef = doc(db, COLLECTIONS.users, uid)

    const qByUserId = query(col, where('userId', '==', uid), limit(limitN))
    const qByUserIdSnake = query(
      col,
      where('user_id', '==', uid),
      limit(limitN)
    )
    const qByUserRef = query(col, where('user', '==', userRef), limit(limitN))

    queueMicrotask(() => {
      setLoading(true)
      setError(null)
    })

    const u1 = onSnapshot(
      qByUserId,
      (snap) => {
        ingestSnapshot(snap, mapRef.current, byUserId)
        publish()
      },
      (err: FirestoreError) => {
        setError(err.message)
        setLoading(false)
      }
    )

    const u2 = onSnapshot(
      qByUserIdSnake,
      (snap) => {
        ingestSnapshot(snap, mapRef.current, byUserIdSnake)
        publish()
      },
      () => {
        /* ignore */
      }
    )

    const u3 = onSnapshot(
      qByUserRef,
      (snap) => {
        ingestSnapshot(snap, mapRef.current, byUserRef)
        publish()
      },
      () => {
        /* ignore */
      }
    )

    return () => {
      u1()
      u2()
      u3()
    }
  }, [userId, limitN])

  return { rows, loading, error }
}
