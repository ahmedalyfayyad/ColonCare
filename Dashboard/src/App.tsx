import { useMemo } from 'react'
import { getFirebaseApp, getAuthInstance, getDb, isFirebaseConfigured } from './firebase'
import { useAuth } from './auth/auth-context'
import { CollectionsDashboard } from './components/CollectionsDashboard'
import { LoginForm } from './components/LoginForm'
import './App.css'

function App() {
  const { user, loading: authLoading, signOut } = useAuth()

  const connectionProbe = useMemo(() => {
    if (!isFirebaseConfigured) {
      return { ok: false as const, message: 'Configuration required' }
    }
    try {
      getFirebaseApp()
      getAuthInstance()
      getDb()
      return { ok: true as const }
    } catch (e) {
      return {
        ok: false as const,
        message: e instanceof Error ? e.message : 'Could not initialize app',
      }
    }
  }, [])

  const showDashboard =
    isFirebaseConfigured && connectionProbe.ok && user && !authLoading

  const needsSetup = !isFirebaseConfigured || !connectionProbe.ok

  return (
    <div className="app-shell">
      <header className="app-header">
        <a className="app-brand" href="/" aria-label="ColonCareFi home">
          <span className="app-brand-mark" aria-hidden>
            C
          </span>
          <span className="app-brand-text">
            <span className="app-brand-name">ColonCareFi</span>
            <span className="app-brand-tag">Care dashboard</span>
          </span>
        </a>
        {user ? (
          <div className="app-header-actions">
            <span className="app-user-email" title={user.email ?? undefined}>
              {user.email}
            </span>
            <button type="button" className="sign-out-btn" onClick={() => signOut()}>
              Sign out
            </button>
          </div>
        ) : null}
      </header>

      <main className="app-main">
        {needsSetup ? (
          <div className="setup-banner" role="status">
            <h2>Setup required</h2>
            {!isFirebaseConfigured ? (
              <p>
                Add your Firebase web app keys to <code>.env</code> (see{' '}
                <code>.env.example</code> in this project).
              </p>
            ) : (
              <p className="status-err">{connectionProbe.message}</p>
            )}
          </div>
        ) : null}

        {authLoading && isFirebaseConfigured && connectionProbe.ok ? (
          <p className="app-loading">Loading…</p>
        ) : null}

        {!authLoading && isFirebaseConfigured && connectionProbe.ok && !user ? (
          <div className="login-main">
            <LoginForm />
          </div>
        ) : null}

        {showDashboard ? <CollectionsDashboard authUser={user} /> : null}
      </main>
    </div>
  )
}

export default App
