/**
 * Renders README.md Mermaid blocks to PNG via @mermaid-js/mermaid-cli,
 * then builds README.pdf via Pandoc (HTML) + Google Chrome headless.
 *
 * Requires: pandoc on PATH, Google Chrome (or set CHROME_PATH).
 * Run: (cd tools/readme-pdf && npm install && npm run pdf)
 */
import {
  readFileSync,
  writeFileSync,
  mkdirSync,
  existsSync,
  unlinkSync,
} from 'node:fs'
import { tmpdir } from 'node:os'
import { randomUUID } from 'node:crypto'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { dirname, join } from 'node:path'
import { execFileSync } from 'node:child_process'

const __dirname = dirname(fileURLToPath(import.meta.url))
const REPO_ROOT = join(__dirname, '..', '..')
const README = join(REPO_ROOT, 'README.md')
const DOCS = join(REPO_ROOT, 'docs')
const ASSETS = join(DOCS, 'readme-pdf-assets')
const INTERMEDIATE_MD = join(DOCS, 'README-print.md')
const INTERMEDIATE_HTML = join(DOCS, 'README-print.html')
const OUT_PDF = join(REPO_ROOT, 'README.pdf')

const MERMAID_RE = /```mermaid\n([\s\S]*?)```/g

function bin(name) {
  return join(__dirname, 'node_modules', '.bin', name)
}

function runMmdc(inputPath, outputPng) {
  const mmdc = bin('mmdc')
  execFileSync(
    mmdc,
    ['-i', inputPath, '-o', outputPng, '-b', 'white', '-s', '2'],
    { stdio: 'inherit' }
  )
}

function resolveChrome() {
  const fromEnv = process.env.CHROME_PATH?.trim()
  if (fromEnv && existsSync(fromEnv)) return fromEnv

  if (process.platform === 'darwin') {
    const p = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
    if (existsSync(p)) return p
  }

  if (process.platform === 'win32') {
    const base =
      process.env.PROGRAMFILES || 'C:\\Program Files'
    const p = join(base, 'Google', 'Chrome', 'Application', 'chrome.exe')
    if (existsSync(p)) return p
  }

  // Linux / fallback: rely on PATH
  return 'google-chrome'
}

/**
 * Pandoc embeds images into a standalone HTML file; Chrome prints that to PDF.
 */
function runMarkdownToPdf(mdPath, finalPdfPath) {
  const docsDir = dirname(mdPath)

  execFileSync(
    'pandoc',
    [
      mdPath,
      '-o',
      INTERMEDIATE_HTML,
      '--standalone',
      '-f',
      'markdown',
      '-t',
      'html5',
      '--embed-resources',
      '--resource-path',
      docsDir,
    ],
    { stdio: 'inherit' }
  )

  const chrome = resolveChrome()
  const fileUrl = pathToFileURL(INTERMEDIATE_HTML).href
  execFileSync(
    chrome,
    [
      '--headless=new',
      '--disable-gpu',
      '--no-pdf-header-footer',
      `--print-to-pdf=${finalPdfPath}`,
      fileUrl,
    ],
    { stdio: 'inherit' }
  )
}

function main() {
  if (!existsSync(README)) {
    console.error('Missing README.md at', README)
    process.exit(1)
  }

  mkdirSync(ASSETS, { recursive: true })

  let md = readFileSync(README, 'utf8')
  let idx = 0
  const replaced = md.replace(MERMAID_RE, (_full, body) => {
    idx += 1
    const base = `diagram-${String(idx).padStart(2, '0')}`
    const mmdPath = join(tmpdir(), `coloncarefi-${base}-${randomUUID()}.mmd`)
    const pngPath = join(ASSETS, `${base}.png`)
    writeFileSync(mmdPath, String(body).trim() + '\n', 'utf8')
    console.error(`Rendering ${base}…`)
    try {
      runMmdc(mmdPath, pngPath)
    } finally {
      try {
        unlinkSync(mmdPath)
      } catch {
        /* ignore */
      }
    }
    return `\n\n![Diagram ${idx}](readme-pdf-assets/${base}.png)\n\n`
  })

  if (idx === 0) {
    console.error('No ```mermaid blocks found in README.md')
  }

  mkdirSync(DOCS, { recursive: true })
  writeFileSync(INTERMEDIATE_MD, replaced, 'utf8')
  console.error('Writing', OUT_PDF)
  runMarkdownToPdf(INTERMEDIATE_MD, OUT_PDF)
  console.error('Done:', OUT_PDF)
}

main()
