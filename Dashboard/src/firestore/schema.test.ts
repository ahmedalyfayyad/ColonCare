import { describe, expect, it } from 'vitest'
import { parseUserDoc } from './schema'

describe('parseUserDoc', () => {
  it('maps explicit uid and keeps document id', () => {
    const user = parseUserDoc('doc-a', {
      uid: 'auth-uid-a',
      email: 'user@example.com',
      displayName: 'User',
    })

    expect(user.uid).toBe('auth-uid-a')
    expect(user.id).toBe('doc-a')
    expect(user.email).toBe('user@example.com')
  })

  it('returns empty uid when source field is missing', () => {
    const user = parseUserDoc('doc-b', {})
    expect(user.uid).toBe('')
    expect(user.id).toBe('doc-b')
  })
})
