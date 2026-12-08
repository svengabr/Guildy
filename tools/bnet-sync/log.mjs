// The console output of sync.mjs: a title, sections with aligned rows, wrapped name lists, a live
// progress line. Colours only on a terminal and without NO_COLOR; a redirected run gets plain text.
const out = process.stdout
const COLOR = out.isTTY && !process.env.NO_COLOR
const WIDTH = Math.max(60, Math.min(out.columns || 100, 110))
const LABEL = 28 // width of a row's label column

const paint = code => s => COLOR ? `\x1b[${code}m${s}\x1b[0m` : String(s)
export const bold = paint('1')
export const dim = paint('2')
export const green = paint('32')
export const yellow = paint('33')
export const red = paint('31')
export const cyan = paint('36')

let progressShown = false
function clearProgress() {
  if (progressShown) {
    out.write('\r\x1b[2K')
    progressShown = false
  }
}
const print = (line = '') => {
  clearProgress()
  out.write(line + '\n')
}

// Letters of a line without the colour codes
const visible = s => String(s).replace(/\x1b\[[0-9;]*m/g, '').length

export function title(text) {
  print()
  print(bold(cyan(text)))
  print(dim('─'.repeat(Math.min(WIDTH, visible(text) + 8))))
}

export function section(text, note) {
  print()
  print(bold(text) + (note ? '  ' + dim(note) : ''))
}

// label  value  note: label padded, value as given (numbers right-aligned in a column of 5)
export function row(label, value, note) {
  const v = typeof value === 'number' ? String(value).padStart(5) : String(value ?? '')
  print(`  ${String(label).padEnd(LABEL)}${v}${note ? '  ' + dim(note) : ''}`)
}

export function info(text) {
  print('  ' + dim(text))
}

// A heading with a count, then the names wrapped to the window, indented
export function list(marker, heading, names) {
  if (!names.length) return
  print(`  ${marker} ${heading} ${dim(`(${names.length})`)}`)
  // wrapped between names, never inside one
  let line = ''
  for (const [i, name] of names.entries()) {
    const part = name + (i < names.length - 1 ? ',' : '')
    if (line && line.length + 1 + part.length > WIDTH - 6) {
      print('      ' + line)
      line = part
    } else line = line ? `${line} ${part}` : part
  }
  if (line) print('      ' + line)
}

export const warn = (heading, names) => list(yellow('!'), heading, names)

// One remark, wrapped under its marker
export function note(text) {
  const [first, ...rest] = wrap(text, WIDTH - 6)
  print(`  ${yellow('!')} ${first}`)
  for (const line of rest) print('    ' + line)
}
export const fail = (heading, names) => list(red('x'), heading, names)

export function done(text, detail) {
  print()
  print(green(bold('» ' + text)))
  if (detail) print('  ' + detail)
}

export function error(text) {
  clearProgress()
  console.error(red(bold('Fehler: ')) + text)
}

// "label  done/total" on one line that rewrites itself; nothing when the output is not a terminal
export function progress(label, done, total) {
  if (!out.isTTY) return
  const width = 24
  const filled = total ? Math.round(done / total * width) : 0
  out.write(`\r\x1b[2K  ${label} ${cyan('█'.repeat(filled))}${dim('░'.repeat(width - filled))} ${done}/${total}`)
  progressShown = true
}

// Words of text in lines of at most width letters
export function wrap(text, width) {
  const lines = []
  let line = ''
  for (const word of String(text).split(' ')) {
    if (line && line.length + 1 + word.length > width) {
      lines.push(line)
      line = word
    } else line = line ? `${line} ${word}` : word
  }
  if (line) lines.push(line)
  return lines
}

// Seconds as "42 s" or "1:05 min"
export function duration(ms) {
  const s = Math.round(ms / 1000)
  return s < 60 ? `${s} s` : `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')} min`
}
