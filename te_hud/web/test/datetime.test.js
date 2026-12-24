/**
 * Date, clock and chat times follow the patterns Lua resolves from
 * Config.Date (shared/datetime.lua); without them the neutral ones apply.
 */
import { dateText, hasDayHalf, timeText } from '../src/hud/datetime'
import { hud } from '../src/store/hud'
import { addMessage, chat } from '../src/chat/store'

export function run() {
  let failed = 0
  const is = (name, got, want) => {
    if (got === want) return
    failed++
    console.error('FAIL ' + name + '\n  got ' + JSON.stringify(got) + ', expected ' + JSON.stringify(want))
  }

  const day = new Date(2026, 11, 2, 18, 5)
  is('iso', dateText(day, 'YYYY-MM-DD'), '2026-12-02')
  is('eu', dateText(day, 'DD.MM.YYYY'), '02.12.2026')
  is('us', dateText(day, 'MM/DD/YYYY'), '12/02/2026')
  is('own, short', dateText(day, 'D/M/YY'), '2/12/26')
  is('no pattern', dateText(day, undefined), '2026-12-02')

  is('24 h', timeText(day, 'HH:mm'), '18:05')
  is('12 h', timeText(day, 'h:mm A'), '6:05 PM')
  is('12 h, two digits', timeText(day, 'hh:mm A'), '06:05 PM')
  is('midnight', timeText(new Date(2026, 0, 1, 0, 7), 'h:mm A'), '12:07 AM')
  is('noon', timeText(new Date(2026, 0, 1, 12, 7), 'h:mm A'), '12:07 PM')
  is('one digit hour', timeText(new Date(2026, 0, 1, 7, 7), 'H.mm'), '7.07')
  is('no pattern: 24 h', timeText(day, undefined), '18:05')

  is('AM/PM shown', hasDayHalf('h:mm A'), true)
  is('AM/PM not shown', hasDayHalf('HH:mm') || hasDayHalf(undefined), false)

  // Chat times
  const before = hud.getKey('config')
  hud.set({ config: { ...before, timePattern: 'h:mm A' } })
  addMessage({ args: ['x'] })
  is('chat time follows the pattern', /^\d{1,2}:\d{2} [AP]M$/.test(chat.getKey('messages').at(-1).time), true)
  hud.set({ config: { ...before, timePattern: 'HH:mm' } })
  addMessage({ args: ['y'] })
  is('chat time 24 h', /^\d{2}:\d{2}$/.test(chat.getKey('messages').at(-1).time), true)
  hud.set({ config: before })

  if (failed) console.error('\n' + failed + ' date and time check(s) failed.')
  else console.log('Date and time checks passed.')
  return failed
}
