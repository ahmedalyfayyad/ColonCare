import { useEffect, useState } from 'react'
import {
  doc,
  onSnapshot,
  setDoc,
  serverTimestamp,
  type FirestoreError,
} from 'firebase/firestore'
import { COLLECTIONS, parseUserDoc, type UserDoc } from '../firestore/schema'
import { getAuthInstance, getDb, isFirebaseConfigured } from '../firebase'

export type UserDocState = {
  row: UserDoc | null
  loading: boolean
  error: string | null
}

/** Creates users/{uid} when missing so it matches rules: path userId === auth.uid */
async function ensureUsersProfile(uid: string): Promise<boolean> {
  const authUser = getAuthInstance().currentUser
  if (!authUser || authUser.uid !== uid) {
    return false
  }

  const name =
    authUser.displayName?.trim() ||
    (authUser.email?.includes('@') ? authUser.email.split('@')[0] : '') ||
    ''
  await setDoc(
    doc(getDb(), COLLECTIONS.users, uid),
    {
      uid,
      email: authUser.email ?? '',
      fullName: name,
      displayName: name,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    },
    { merge: true }
  )
  return true
}

type UseUserDocumentOptions = {
  /** When false, a missing profile doc is not auto-created (e.g. admin viewing another user). */
  ensureIfMissing?: boolean
}

export function useUserDocument(
  uid: string | null,
  options: UseUserDocumentOptions = {}
): UserDocState {
  const { ensureIfMissing = true } = options
  const [row, setRow] = useState<UserDoc | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  useEffect(() => {
    if (!isFirebaseConfigured || !uid) {
      queueMicrotask(() => {
        setRow(null)
        setLoading(false)
        setError(null)
      })
      return
    }

    const ref = doc(getDb(), COLLECTIONS.users, uid)
    const unsub = onSnapshot(
      ref,
      (snap) => {
        setError(null)
        if (!snap.exists()) {
          if (!ensureIfMissing) {
            setRow(null)
            setLoading(false)
            return
          }
          ensureUsersProfile(uid)
            .then((wrote) => {
              if (!wrote) {
                setRow(null)
                setLoading(false)
              }
            })
            .catch((e: unknown) => {
              setError(
                e instanceof Error ? e.message : 'Could not create user profile'
              )
              setRow(null)
              setLoading(false)
            })
          return
        }
        setRow(
          parseUserDoc(snap.id, snap.data() as Record<string, unknown>)
        )
        setLoading(false)
      },
      (err: FirestoreError) => {
        setError(err.message)
        setRow(null)
        setLoading(false)
      }
    )
    return () => unsub()
  }, [uid, ensureIfMissing])

  return { row, loading, error }
}
