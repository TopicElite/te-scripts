// Whether the voice server card stands. Only a voice script with a client
// plugin (yaca-voice, SaltyChat with TeamSpeak) reports a connection the
// player can fix; pma-voice, mumble-voip or no voice script at all never show
// it (supports.plugin from te_bridge getVoiceFeatures().pluginState).
const IN_CHANNEL = { IN_INGAME_CHANNEL: true, IN_EXCLUDED_CHANNEL: true }

export function voiceCardShown(voice, edit) {
  if (edit) return true
  if (!voice || !voice.supports || voice.supports.plugin !== true) return false
  return !IN_CHANNEL[voice.plugin]
}
