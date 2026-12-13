import type { Timestamp } from 'firebase/firestore'

export function formatTimestamp(value: Timestamp | undefined | null): string {
  if (!value || typeof value.toDate !== 'function') return '—'
  try {
    return value.toDate().toLocaleString()
  } catch {
    return '—'
  }
}

/** Calendar date only (matches Prediction.predictionDate style). */
export function formatDateOnly(value: Timestamp | undefined | null): string {
  if (!value || typeof value.toDate !== 'function') return '—'
  try {
    return value.toDate().toLocaleDateString()
  } catch {
    return '—'
  }
}

export function imageDataUrl(raw: string): string | null {
  const t = raw?.trim()
  if (!t) return null
  if (t.startsWith('data:')) return t
  if (t.startsWith('/9j/')) return `data:image/jpeg;base64,${t}`
  return `data:image/png;base64,${t}`
}

export function truncateMiddle(s: string, max = 48): string {
  if (s.length <= max) return s
  const half = Math.floor((max - 3) / 2)
  return `${s.slice(0, half)}…${s.slice(-half)}`
}
