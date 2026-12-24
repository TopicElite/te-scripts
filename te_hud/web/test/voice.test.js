/**
 * The voice server card stands only for a voice script with a client plugin
 * (yaca-voice, SaltyChat): pma-voice, mumble-voip or no voice script at all
 * never report a plugin state the player could fix.
 */
import { voiceCardShown } from '../src/hud/voiceCard'

export function run() {
  let failed = 0
  const check = (name, ok) => {
    if (!ok) { failed++; console.error('FAIL ' + name) }
  }

  const withPlugin = (plugin) => ({ plugin, supports: { plugin: true } })
  const withoutPlugin = (plugin) => ({ plugin, supports: { plugin: false } })

  check('no voice state: hidden', voiceCardShown(undefined, false) === false)
  check('no voice script (no supports): hidden', voiceCardShown({ plugin: 'NOT_CONNECTED' }, false) === false)
  check('pma-voice / mumble-voip not connected: hidden', voiceCardShown(withoutPlugin('NOT_CONNECTED'), false) === false)
  check('plugin script not connected: shown', voiceCardShown(withPlugin('NOT_CONNECTED'), false) === true)
  check('plugin script wrong channel: shown', voiceCardShown(withPlugin('CONNECTED'), false) === true)
  check('plugin script outdated: shown', voiceCardShown(withPlugin('OUTDATED_VERSION'), false) === true)
  check('plugin script in game channel: hidden', voiceCardShown(withPlugin('IN_INGAME_CHANNEL'), false) === false)
  check('plugin script excluded channel: hidden', voiceCardShown(withPlugin('IN_EXCLUDED_CHANNEL'), false) === false)
  check('layout editor always shows it', voiceCardShown(withoutPlugin('NOT_CONNECTED'), true) === true)
  check('layout editor without voice state', voiceCardShown(undefined, true) === true)

  if (failed) console.error('\n' + failed + ' voice card check(s) failed.')
  else console.log('Voice card checks passed.')
  return failed
}
