/**
 * Text from scripts: line breaks, **bold**, lists and headings.
 *
 * ox_lib rendered Markdown here. A Markdown package would be a new dependency,
 * and the scripts use practically only these four things. Everything is built
 * as React elements, never inserted as HTML text: whatever tags a script (or a
 * player name in it) brings along stays readable text.
 */

/** From JSON an empty Lua table arrives as `[]`, one with gaps as an object. */
export function toList(value) {
  if (Array.isArray(value)) return value
  if (value && typeof value === 'object') return Object.values(value)
  return []
}

/** `**bold**` within a line. */
export function inline(text) {
  const source = text === undefined || text === null ? '' : String(text)
  if (source.indexOf('**') === -1) return source

  return source.split(/(\*\*[^*]+\*\*)/g).map((part, index) => {
    if (part.length > 4 && part.startsWith('**') && part.endsWith('**')) {
      // eslint-disable-next-line react/no-array-index-key
      return <strong key={index}>{part.slice(2, -2)}</strong>
    }
    return part
  })
}

const BULLET = /^\s*[-*+]\s+(.*)$/
const NUMBER = /^\s*\d+[.)]\s+(.*)$/
const HEADING = /^\s*#{1,6}\s+(.*)$/

export function RichText({ text }) {
  const lines = String(text === undefined || text === null ? '' : text)
    .replace(/\r/g, '')
    .replace(/\\n/g, '\n')
    .split('\n')

  const blocks = []
  let paragraph = []
  let list = null

  function closeParagraph() {
    if (paragraph.length > 0) blocks.push({ kind: 'p', lines: paragraph })
    paragraph = []
  }

  function closeList() {
    if (list) blocks.push(list)
    list = null
  }

  lines.forEach((line) => {
    const bullet = line.match(BULLET)
    const number = bullet ? null : line.match(NUMBER)
    const heading = line.match(HEADING)

    if (bullet || number) {
      closeParagraph()
      const kind = bullet ? 'ul' : 'ol'
      if (list && list.kind !== kind) closeList()
      if (!list) list = { kind, items: [] }
      list.items.push((bullet || number)[1])
    } else if (heading) {
      closeParagraph()
      closeList()
      blocks.push({ kind: 'h', text: heading[1] })
    } else if (line.trim() === '') {
      closeParagraph()
      closeList()
    } else {
      closeList()
      paragraph.push(line.replace(/\s+$/, ''))
    }
  })

  closeParagraph()
  closeList()

  // The index as key is right here: the text comes finished from Lua and does
  // not change while the window is open.
  /* eslint-disable react/no-array-index-key */
  return (
    <div className="sf-rich">
      {blocks.map((block, index) => {
        if (block.kind === 'h') {
          return <p key={index} className="sf-rich__head">{inline(block.text)}</p>
        }

        if (block.kind === 'ul' || block.kind === 'ol') {
          const List = block.kind
          return (
            <List key={index} className="sf-rich__list">
              {block.items.map((item, itemIndex) => <li key={itemIndex}>{inline(item)}</li>)}
            </List>
          )
        }

        return (
          <p key={index}>
            {block.lines.map((line, lineIndex) => (
              <span key={lineIndex}>
                {lineIndex > 0 ? <br /> : null}
                {inline(line)}
              </span>
            ))}
          </p>
        )
      })}
    </div>
  )
  /* eslint-enable react/no-array-index-key */
}
