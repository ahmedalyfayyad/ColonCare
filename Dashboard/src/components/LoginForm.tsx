import { useState, type FormEvent } from 'react'
import { useAuth } from '../auth/auth-context'
import './LoginForm.css'

export function LoginForm() {
  const { signIn } = useAuth()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault()
    setError(null)
    setSubmitting(true)
    try {
      await signIn(email, password)
    } catch (err) {
      setError(
        err instanceof Error ? err.message : 'Sign-in failed. Try again.'
      )
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <section className="login-card" aria-labelledby="login-heading">
      <h2 id="login-heading" className="login-title">
        Welcome back
      </h2>
      <p className="login-lead">
        Sign in with your ColonCareFi account to view health and care data.
      </p>
      <form className="login-form" onSubmit={handleSubmit}>
        <label className="login-label">
          <span>Email</span>
          <input
            type="email"
            autoComplete="username"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            required
            disabled={submitting}
          />
        </label>
        <label className="login-label">
          <span>Password</span>
          <input
            type="password"
            autoComplete="current-password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            required
            disabled={submitting}
          />
        </label>
        {error ? (
          <p className="login-error" role="alert">
            {error}
          </p>
        ) : null}
        <button type="submit" className="login-submit" disabled={submitting}>
          {submitting ? 'Signing in…' : 'Sign in'}
        </button>
      </form>
    </section>
  )
}
