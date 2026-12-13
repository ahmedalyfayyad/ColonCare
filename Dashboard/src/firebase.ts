import { initializeApp, type FirebaseApp, type FirebaseOptions } from 'firebase/app'
import { initializeAppCheck, ReCaptchaV3Provider } from 'firebase/app-check'
import { getAuth, type Auth } from 'firebase/auth'
import { getFirestore, type Firestore } from 'firebase/firestore'
import { getAnalytics, type Analytics } from 'firebase/analytics'

function buildConfig(): FirebaseOptions {
  const config: FirebaseOptions = {
    apiKey: import.meta.env.VITE_FIREBASE_API_KEY,
    authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN,
    projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID,
    storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET,
    messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID,
    appId: import.meta.env.VITE_FIREBASE_APP_ID,
  }
  const measurementId = import.meta.env.VITE_FIREBASE_MEASUREMENT_ID?.trim()
  if (measurementId) {
    config.measurementId = measurementId
  }
  return config
}

const requiredKeys: (keyof FirebaseOptions)[] = [
  'apiKey',
  'authDomain',
  'projectId',
  'storageBucket',
  'messagingSenderId',
  'appId',
]

function configReady(): boolean {
  const c = buildConfig()
  return requiredKeys.every((key) => {
    const value = c[key]
    return typeof value === 'string' && value.trim().length > 0
  })
}

export const isFirebaseConfigured = configReady()

let app: FirebaseApp | undefined

export function getFirebaseApp(): FirebaseApp {
  if (!configReady()) {
    throw new Error(
      'Firebase is not configured. Copy .env.example to .env and add your web app keys from the Firebase console.'
    )
  }
  if (!app) {
    app = initializeApp(buildConfig())
  }
  return app
}

let auth: Auth | undefined

export function getAuthInstance(): Auth {
  if (!auth) {
    auth = getAuth(getFirebaseApp())
  }
  return auth
}

let db: Firestore | undefined

export function getDb(): Firestore {
  if (!db) {
    const app = getFirebaseApp()
    const dbId = import.meta.env.VITE_FIRESTORE_DATABASE_ID?.trim()
    db = dbId ? getFirestore(app, dbId) : getFirestore(app)
  }
  return db
}

let appCheckReady = false

/**
 * Call once before Firestore reads (e.g. from main.tsx). Required when App Check is
 * enforced for Firestore. Set VITE_FIREBASE_APPCHECK_SITE_KEY (+ optional debug token in dev).
 */
export function initAppCheck(): void {
  if (!isFirebaseConfigured || typeof window === 'undefined' || appCheckReady) {
    return
  }
  const siteKey = import.meta.env.VITE_FIREBASE_APPCHECK_SITE_KEY?.trim()
  if (!siteKey) {
    return
  }
  const dbg = import.meta.env.VITE_FIREBASE_APPCHECK_DEBUG_TOKEN?.trim()
  if (import.meta.env.DEV) {
    type WinDbg = Window & { FIREBASE_APPCHECK_DEBUG_TOKEN?: boolean | string }
    const w = window as WinDbg
    w.FIREBASE_APPCHECK_DEBUG_TOKEN = dbg && dbg.length > 0 ? dbg : true
  }
  const app = getFirebaseApp()
  initializeAppCheck(app, {
    provider: new ReCaptchaV3Provider(siteKey),
    isTokenAutoRefreshEnabled: true,
  })
  appCheckReady = true
}

let analytics: Analytics | undefined

/** Call once from the browser entry (e.g. main.tsx). No-op without measurementId or outside the browser. */
export function initAnalytics(): void {
  if (!configReady()) return
  if (!import.meta.env.VITE_FIREBASE_MEASUREMENT_ID?.trim()) return
  if (typeof window === 'undefined') return
  try {
    analytics = getAnalytics(getFirebaseApp())
  } catch {
    // Unsupported environment (e.g. some embedded browsers)
  }
}

export function getAnalyticsInstance(): Analytics | undefined {
  return analytics
}
