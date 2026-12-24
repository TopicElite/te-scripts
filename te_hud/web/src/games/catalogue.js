/*
 * Every game exports.te_hud:PlayGame knows. The key is the name the server of
 * the calling script sends in round.game.
 *
 * New game: its own file games/<name>.js with
 *   export default function <name>(game) { ...; return { keydown, keyup, blur } }
 * and here one import line plus an entry. The session (game) lives in
 * session.js; the rules for the check on the server (minimum duration,
 * maximum score) belong in the calling script, not here.
 */
import pins from './pins'
import signal from './signal'
import drill from './drill'
import search from './search'
import parts from './parts'
import tracker from './tracker'
import cutter from './cutter'
import circuit from './circuit'

export const GAMES = {
  pins,
  signal,
  drill,
  search,
  parts,
  tracker,
  cutter,
  circuit,
}
