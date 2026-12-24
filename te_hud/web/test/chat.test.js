/**
 * The chat takes messages in the format of the cfx chat (chat:addMessage):
 * what players type is always escaped, colour codes become well-formed spans,
 * templates and suggestions behave as scripts expect.
 */
import { colourCodes, escapeHtml, fillTemplate, renderMessage, suggest } from '../src/chat/format'
import { addMessage, chat, handleChat } from '../src/chat/store'
import { CHAT_SIZE, chatSize, roomBelow, suggestRoom } from '../src/chat/size'
import { buildLayout, decodeLayout, encodeLayout, migrate } from '../src/hud/layoutModel'

export function run() {
  let failed = 0
  const check = (name, ok, detail) => {
    if (!ok) {
      failed++
      console.error('FAIL ' + name + (detail === undefined ? '' : '\n  ' + JSON.stringify(detail)))
    }
  }

  const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

  // Escaping
  check('html in args is escaped', renderMessage({ args: ['A', '<img src=x onerror=1>'] }).html.indexOf('<img') < 0)
  check('quotes escaped', escapeHtml('"\'') === '&quot;&#39;')

  // Default layout of a line
  const two = renderMessage({ args: ['Alex', 'hello'] })
  check('two args: name and text', two.html.indexOf('chat-name">Alex<') > 0 && two.html.indexOf('hello') > 0 && !two.solo, two)
  const one = renderMessage({ args: ['just text'] })
  check('one arg: no name', one.html === 'just text' && one.solo, one)
  const empty = renderMessage({ args: ['', 'text only'] })
  check('empty author counts as no name', empty.html === 'text only' && empty.solo, empty)
  const many = renderMessage({ args: ['Alex', 'a', 'b'] })
  check('more args than places are joined', many.html.indexOf('a b') > 0, many)
  check('string message', renderMessage('plain').html === 'plain')

  // Colour
  check('rgb colour', renderMessage({ args: ['x'], color: [255, 0, 0] }).color === 'rgb(255,0,0)')
  check('bad colour ignored', renderMessage({ args: ['x'], color: 'red' }).color === null)

  // Colour codes
  const coded = colourCodes('^1red^rplain')
  check('colour code becomes a closed span', /^<span style="color:[^"]+">red<\/span>plain$/.test(coded), coded)
  check('bold code', colourCodes('^*b').indexOf('font-weight:600') > 0)
  check('no codes: unchanged', colourCodes('abc') === 'abc')
  check('codes in args cannot open tags', renderMessage({ args: ['^1<b>'] }).html.indexOf('<b>') < 0)

  // Templates
  check('index placeholders', fillTemplate('<i>{0}</i>-{1}', ['a', 'b']) === '<i>a</i>-b')
  check('named params', fillTemplate('{who} says', [], { who: 'Sam' }) === 'Sam says')
  check('missing placeholder is empty', fillTemplate('[{3}]', ['a']) === '[]')
  check('template html stays, args escaped', fillTemplate('<b>{0}</b>', ['<x>']) === '<b>&lt;x&gt;</b>')
  check('codes in template text, not in tags', fillTemplate('<b class="^1">^1{0}</b>', ['z']).indexOf('class="^1"') > 0)
  const registered = renderMessage({ args: ['Hi'], templateId: 'mine' }, { mine: '<u>{0}</u>' })
  check('registered template by id', registered.html === '<u>Hi</u>', registered)
  check('own template replaces default', renderMessage({ args: ['A', 'B'] }, { default: '{1}/{0}' }).html === 'B/A')
  check('template in message', renderMessage({ args: ['x'], template: '<s>{0}</s>' }).html === '<s>x</s>')

  // Suggestions
  const custom = { '/me': { name: '/me', help: 'Act', params: [{ name: 'text', help: 'What' }] } }
  const commands = ['/me', '/medic', '/hud', '/e']
  const forM = suggest('/m', custom, commands)
  check('prefix matches', forM.list.map((s) => s.name).join(',') === '/me,/medic', forM)
  check('custom entry wins over bare name', forM.list[0].help === 'Act')
  check('no slash, no suggestions', suggest('me', custom, commands).list.length === 0)
  const args = suggest('/me waves ', custom, commands)
  check('typing arguments: exact entry and param index', args.list.length === 1 && args.param === 1, args)
  check('unknown command with args: nothing', suggest('/nope x', custom, commands).list.length === 0)
  check('case-insensitive', suggest('/HU', custom, commands).list.length === 1)

  // Store
  handleChat({ op: 'sync', config: { on: true, maxMessages: 10 }, suggestions: [], templates: {}, commands: [] })
  for (let i = 0; i < 15; i++) addMessage({ args: ['n' + i] })
  check('window keeps at most maxMessages', chat.getKey('messages').length === 10)
  check('oldest lines go first', chat.getKey('messages')[9].html === 'n14')
  handleChat({ op: 'clear' })
  check('clear empties', chat.getKey('messages').length === 0)
  handleChat({ op: 'suggest', list: [{ name: '/x', help: '', params: [] }] })
  handleChat({ op: 'unsuggest', name: '/x' })
  check('suggestion removed', !chat.getKey('suggestions')['/x'])
  handleChat({ op: 'template', id: 't1', html: '{0}!' })
  handleChat({ op: 'message', message: { args: ['hey'], templateId: 't1' } })
  check('template registered at runtime applies', chat.getKey('messages')[0].html === 'hey!')
  handleChat({ op: 'sync', config: { on: false } })
  check('switching off closes the input', chat.getKey('open') === false)

  // Size: stored in the layout as w.chat.w / w.chat.h
  const vp = { w: 1778, h: 1000 }
  const plain = buildLayout('strip')
  check('size: a layout without one keeps the default', same(chatSize(migrate(JSON.stringify(plain)).w.chat, 1, vp), { w: 480, h: 264 }))
  check('size: nothing is written into such a layout', !('w' in migrate(JSON.stringify(plain)).w.chat))
  const sized = buildLayout('strip')
  sized.w.chat = { ...sized.w.chat, w: 700.4, h: 5000 }
  sized.w.clock = { ...sized.w.clock, w: 300 }
  const kept = migrate(JSON.stringify(sized))
  check('size: kept, rounded and limited', kept.w.chat.w === 700 && kept.w.chat.h === CHAT_SIZE.h.max, kept.w.chat)
  check('size: only for displays that have one', !('w' in kept.w.clock), kept.w.clock)
  check('size: the share code carries it', same(decodeLayout(encodeLayout(kept)).w.chat, kept.w.chat))
  const bad = migrate(JSON.stringify({ ...sized, w: { chat: { ...sized.w.chat, w: 'wide', h: null } } }))
  check('size: rubbish falls back to the default', same(chatSize(bad.w.chat, 1, vp), { w: 480, h: 264 }), bad.w.chat)
  ;[[1778, 1], [1778, 1.4], [2389, 1.4], [1333, 1.4], [1778, 0.7]].forEach(([w, scale]) => {
    ;[['l', 'b', 24, 300], ['r', 't', 24, 110], ['c', 'c', 0, 0]].forEach(([ax, ay, x, y]) => {
      const s = chatSize({ ax, ay, x, y, w: 900, h: 600 }, scale, { w, h: 1000 })
      const right = (ax === 'c' ? 0 : x) + s.w * scale
      const top = (ay === 'c' ? 0 : y) + (s.h + 40) * scale
      check('size: stays on screen ' + [w, scale, ax, ay], right <= w && top <= 1000, s)
    })
  })

  // Suggestions below the input
  const roomy = suggestRoom(300, 390)
  check('suggestions: enough room, nothing moves', roomy.lift === 0 && roomy.max > 200, roomy)
  const low = suggestRoom(4, 600)
  check('suggestions: at the bottom the window lifts for the whole list', low.lift > 200 && low.max === roomy.max, low)
  check('suggestions: they end on screen', 4 + low.lift >= low.max + 6, low)
  const tight = suggestRoom(4, 20)
  check('suggestions: no room above either, a shorter list that scrolls', tight.max >= 120 && tight.max < roomy.max && 4 + tight.lift >= tight.max + 6, tight)

  // The minimap below the window counts as the floor, beside it it does not
  const win = { left: 24, right: 504, bottom: 730 }
  check('room below: no map, to the screen edge', roomBelow(win, null, 1000) === 270)
  check('room below: the map below the window', roomBelow(win, { left: 20, right: 269, top: 815, bottom: 970 }, 1000) === 85)
  check('room below: a map beside the window does not count', roomBelow(win, { left: 600, right: 849, top: 815, bottom: 970 }, 1000) === 270)
  check('room below: a map above the input does not count', roomBelow(win, { left: 20, right: 269, top: 600, bottom: 755 }, 1000) === 270)

  if (failed) console.error('\n' + failed + ' chat check(s) failed.')
  else console.log('Chat checks passed.')
  return failed
}
