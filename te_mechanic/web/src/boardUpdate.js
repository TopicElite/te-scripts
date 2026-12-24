/**
 * The open tablet after an 'update' from Lua (client/ui/nui.lua, Nui.refresh).
 *
 * 'carrying' is reset first: Lua sends nil for "towing nothing", and nil does
 * not exist in the message, so the old plate would stay and keep "Accept"
 * locked.
 *
 * 'workshop' is MERGED, not replaced: the update only sends what changes,
 * and the shelf list ('areas') only comes on open. A flat replace would
 * delete it on the first pass.
 */
export function mergeUpdate(prev, data) {
  if (!prev) return prev
  return {
    ...prev,
    carrying: null,
    ...data,
    workshop: { ...prev.workshop, ...(data.workshop ?? {}) },
  }
}
