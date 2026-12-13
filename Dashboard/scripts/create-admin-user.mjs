/**
 * Creates a Firebase Auth user (email/password) using the Web API key.
 * Loads ADMIN_EMAIL, ADMIN_PASSWORD, VITE_FIREBASE_API_KEY from the environment
 * (use: node --env-file=.env scripts/create-admin-user.mjs)
 */
const apiKey = process.env.VITE_FIREBASE_API_KEY
const email = process.env.ADMIN_EMAIL
const password = process.env.ADMIN_PASSWORD

if (!apiKey?.trim()) {
  console.error('Missing VITE_FIREBASE_API_KEY')
  process.exit(1)
}
if (!email?.trim() || !password?.trim()) {
  console.error(
    'Set ADMIN_EMAIL and ADMIN_PASSWORD in .env (see .env.example), then run:'
  )
  console.error('  npm run create-admin')
  process.exit(1)
}

const url = `https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=${apiKey}`
const res = await fetch(url, {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({
    email: email.trim(),
    password,
    returnSecureToken: true,
  }),
})

const data = await res.json()

if (!res.ok) {
  console.error('Auth API error:', data.error?.message || data)
  if (data.error?.message?.includes('EMAIL_EXISTS')) {
    console.error('\nUser already exists. Sign in with that email or delete the user in the console.')
  }
  process.exit(1)
}

console.log('Admin user created successfully.')
console.log('  Email:', email.trim())
console.log('Sign in on the dashboard with this email and ADMIN_PASSWORD from .env.')
