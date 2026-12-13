import { useEffect, useRef, useState } from 'react'
import {
  collection,
  doc,
  limit,
  onSnapshot,
  query,
  where,
  type FirestoreError,
  type QueryDocumentSnapshot,
} from 'firebase/firestore'
import { COLLECTIONS } from '../firestore/schema'
import { getDb, isFirebaseConfigured } from '../firebase'

export type QueryState<T> = {
  rows: T[]
  loading: boolean
  error: string | null
}

type Options = {
  limitN?: number
  /** Matches documents where any of userId, user_id, or user → users/{uid} equals this UID. */
  userId?: string | null
}

function fieldMillis(
  data: Record<string, unknown>,
  field: string | null | undefined
): number {
  if (!field) return 0
  const v = data[field]
  if (
    v &&
    typeof v === 'object' &&
    'toMillis' in v &&
    typeof (v as { toMillis: () => number }).toMillis === 'function'
  ) {
    try {
      return (v as { toMillis: () => number }).toMillis()
    } catch {
      return 0
    }
  }
  return 0
}

function sortKeyForDoc(
  data: Record<string, unknown>,
  orderByField: string | null
): number {
  if (!orderByField) return 0
  let m = fieldMillis(data, orderByField)
  if (m === 0 && orderByField === 'createdAt') {
    m = fieldMillis(data, 'updatedAt')
  }
  if (m === 0 && orderByField === 'updatedAt') {
    m = fieldMillis(data, 'createdAt')
  }
  return m
}

type Branch = [QueryDocumentSnapshot[], QueryDocumentSnapshot[], QueryDocumentSnapshot[]]

export function useFirestoreQuery<T>(
  path: string,
  mapDoc: (id: string, data: Record<string, unknown>) => T,
  orderByField: string | null,
  options: Options = {}
): QueryState<T> {
  const { limitN = 75, userId } = options
  const [rows, setRows] = useState<T[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const mapRef = useRef(mapDoc)
  const branchesRef = useRef<Branch>([[], [], []])

  useEffect(() => {
    mapRef.current = mapDoc
  }, [mapDoc])

  useEffect(() => {
    if (!isFirebaseConfigured) {
      queueMicrotask(() => {
        setLoading(false)
        setError('Firebase is not configured')
        setRows([])
      })
      return
    }

    if (!userId?.trim()) {
      queueMicrotask(() => {
        setRows([])
        setLoading(false)
        setError(null)
      })
      return
    }

    const uid = userId.trim()
    const fetchCap = Math.min(500, Math.max(limitN * 3, 120))
    const db = getDb()
    const col = collection(db, path)
    const userRef = doc(db, COLLECTIONS.users, uid)

    const qUserId = query(col, where('userId', '==', uid), limit(fetchCap))
    const qUserIdSnake = query(col, where('user_id', '==', uid), limit(fetchCap))
    const qUserRef = query(col, where('user', '==', userRef), limit(fetchCap))

    branchesRef.current = [[], [], []]
    queueMicrotask(() => {
      setLoading(true)
      setError(null)
    })

    const rebuild = () => {
      const map = new Map<string, QueryDocumentSnapshot>()
      for (const d of branchesRef.current[0]) map.set(d.id, d)
      for (const d of branchesRef.current[1]) map.set(d.id, d)
      for (const d of branchesRef.current[2]) map.set(d.id, d)

      const sorted = [...map.values()].sort((a, b) => {
        const da = a.data() as Record<string, unknown>
        const dbt = b.data() as Record<string, unknown>
        return sortKeyForDoc(dbt, orderByField) - sortKeyForDoc(da, orderByField)
      })

      setRows(
        sorted
          .slice(0, limitN)
          .map((d) => mapRef.current(d.id, d.data() as Record<string, unknown>))
      )
      setError(null)
      setLoading(false)
    }

    const unsub0 = onSnapshot(
      qUserId,
      (snap) => {
        branchesRef.current[0] = snap.docs
        rebuild()
      },
      (err: FirestoreError) => {
        setError(err.message)
        setLoading(false)
      }
    )

    const unsub1 = onSnapshot(
      qUserIdSnake,
      (snap) => {
        branchesRef.current[1] = snap.docs
        rebuild()
      },
      () => {
        /* user_id field may be absent in this collection */
      }
    )

    const unsub2 = onSnapshot(
      qUserRef,
      (snap) => {
        branchesRef.current[2] = snap.docs
        rebuild()
      },
      () => {
        /* user DocumentReference may be absent */
      }
    )

    return () => {
      unsub0()
      unsub1()
      unsub2()
    }
  }, [path, orderByField, limitN, userId])

  return { rows, loading, error }
}
