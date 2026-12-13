import { useEffect, useState } from 'react'
import type { User } from 'firebase/auth'

export function useDashboardAdminClaim(user: User | null) {
  const [isDashboardAdmin, setIsDashboardAdmin] = useState(false)
  const [loading, setLoading] = useState(!!user)

  useEffect(() => {
    if (!user) {
      queueMicrotask(() => {
        setIsDashboardAdmin(false)
        setLoading(false)
      })
      return
    }

    let cancel = false
    queueMicrotask(() => {
      if (!cancel) setLoading(true)
    })

    user
      .getIdTokenResult()
      .then((r) => {
        if (cancel) return
        const v = r.claims.dashboardAdmin
        setIsDashboardAdmin(
          v === true || v === 'true' || v === 1 || v === '1'
        )
      })
      .catch(() => {
        if (!cancel) setIsDashboardAdmin(false)
      })
      .finally(() => {
        if (!cancel) setLoading(false)
      })

    return () => {
      cancel = true
    }
  }, [user])

  /** Force refresh after granting custom claims in the console / Admin SDK. */
  async function refreshClaims(): Promise<void> {
    if (!user) return
    await user.getIdToken(true)
    const r = await user.getIdTokenResult()
    const v = r.claims.dashboardAdmin
    setIsDashboardAdmin(v === true || v === 'true' || v === 1 || v === '1')
  }

  return { isDashboardAdmin, claimsLoading: loading, refreshClaims }
}
