import { useEffect, useState } from 'react'
import {
  collection,
  limit,
  onSnapshot,
  query,
  type FirestoreError,
} from 'firebase/firestore'
import { COLLECTIONS, parseUserDoc, type UserDoc } from '../firestore/schema'
import { getDb, isFirebaseConfigured } from '../firebase'

/**
 * Lists `users/{docId}` documents (doc id is typically the Auth UID).
 * Works for dashboard admins only (see firestore.rules); keep `enabled` false otherwise.
 */
export function useFirestoreUsersList(enabled: boolean): {
  users: UserDoc[]
  loading: boolean
  error: string | null
} {
  const [users, setUsers] = useState<UserDoc[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!isFirebaseConfigured || !enabled) {
      queueMicrotask(() => {
        setUsers([])
        setLoading(false)
        setError(null)
      })
      return
    }

    queueMicrotask(() => {
      setLoading(true)
    })
    const q = query(collection(getDb(), COLLECTIONS.users), limit(200))
    const unsub = onSnapshot(
      q,
      (snap) => {
        const list = snap.docs
          .map((d) => parseUserDoc(d.id, d.data() as Record<string, unknown>))
          .sort((a, b) => {
            const ae = (a.email || a.displayName || a.id).toLowerCase()
            const be = (b.email || b.displayName || b.id).toLowerCase()
            return ae.localeCompare(be)
          })
        setUsers(list)
        setError(null)
        setLoading(false)
      },
      (err: FirestoreError) => {
        setError(err.message)
        setUsers([])
        setLoading(false)
      }
    )
    return () => unsub()
  }, [enabled])

  return { users, loading, error }
}
