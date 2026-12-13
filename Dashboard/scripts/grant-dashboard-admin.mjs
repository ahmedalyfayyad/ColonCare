/**
 * Grants custom claim { dashboardAdmin: true } so the dashboard can query any user's Firestore rows (with updated rules).
 *
 * Service account JSON:
 * - Default: `Dashboard/colon-care-190a8-firebase.json` if present, or
 * - Set FIREBASE_SERVICE_ACCOUNT_JSON to any path.
 *
 * Email: GRANT_DASHBOARD_ADMIN_EMAIL, or ADMIN_EMAIL from .env if unset.
 *
 * Run: npm run grant-dashboard-admin (loads .env via package.json)
 */
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { initializeApp, cert } from 'firebase-admin/app'
import { getAuth } from 'firebase-admin/auth'

const __dirname = dirname(fileURLToPath(import.meta.url))
const defaultKeyPath = join(__dirname, '..', 'colon-care-190a8-firebase.json')

const keyPath =
  process.env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim() ||
  (existsSync(defaultKeyPath) ? defaultKeyPath : '')

const email =
  process.env.GRANT_DASHBOARD_ADMIN_EMAIL?.trim() ||
  process.env.ADMIN_EMAIL?.trim()

if (!keyPath || !email) {
  console.error(
    keyPath
      ? 'Set GRANT_DASHBOARD_ADMIN_EMAIL or ADMIN_EMAIL in .env (dashboard user email).'
      : 'No service account JSON: add Dashboard/colon-care-190a8-firebase.json or set FIREBASE_SERVICE_ACCOUNT_JSON in .env.'
  )
  process.exit(1)
}

const serviceAccount = JSON.parse(readFileSync(keyPath, 'utf8'))
initializeApp({ credential: cert(serviceAccount) })

const auth = getAuth()
const user = await auth.getUserByEmail(email)
const existing = user.customClaims ?? {}

await auth.setCustomUserClaims(user.uid, {
  ...existing,
  dashboardAdmin: true,
})

console.log('OK: dashboardAdmin custom claim set for', email)
console.log('UID:', user.uid)
console.log('Next: npm run deploy:rules  →  user signs out/in or uses Refresh token.')
