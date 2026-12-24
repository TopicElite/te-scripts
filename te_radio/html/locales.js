/* Texts of the radio window. The language comes from the setting `locale` (message setLanguage). */
(function () {
  const TEXTS = {
    en: {
      channels: 'Channels', traffic: 'Radio traffic', device: 'Radio', toggle: 'Show / hide', ready: 'Ready',
      no_signal: 'No signal', volume: 'Volume', mute: 'Mute', target: 'Target channel', connect: 'Connect',
      leave: 'Leave', save_frequency: 'Save frequency', name: 'Name', saved: 'Saved', radio_name: 'Radio name',
      new_name: 'New radio name', save: 'Save', only_now: 'Only now', reset: 'Reset', animation: 'Radio animation',
      frequencies: 'Frequencies', lock: 'Lock', locked: 'Locked', shortwave: 'Short-wave radio', display: 'Display',
      arrange: 'Arrange windows', device_section: 'Device', switch_off: 'Switch off', active: 'Active', join: 'Join',
      options: 'Options', layout_bar: 'Drag the windows · the eye hides one', default: 'Default', done: 'Done',
      sending: 'SENDING', free: 'free', muted: 'Muted', talk_channel: 'Talk channel', channel: 'Channel',
      sw: 'SW', shortwave_state: 'Short-wave radio: ', on: 'on', off: 'off', device_off: 'Switch radio off',
      device_on: 'Switch radio on', nothing_saved: 'Nothing saved yet.', ok: 'OK'
    },
    de: {
      channels: 'Kanäle', traffic: 'Funkverkehr', device: 'Funkgerät', toggle: 'Ein-/Ausblenden', ready: 'Bereit',
      no_signal: 'Kein Signal', volume: 'Lautstärke', mute: 'Stumm', target: 'Zielkanal', connect: 'Verbinden',
      leave: 'Verlassen', save_frequency: 'Frequenz sichern', name: 'Name', saved: 'Gespeichert', radio_name: 'Funkname',
      new_name: 'Neuer Funkname', save: 'Speichern', only_now: 'Nur jetzt', reset: 'Zurück', animation: 'Funkanimation',
      frequencies: 'Frequenzen', lock: 'Sperren', locked: 'Gesperrte', shortwave: 'Kurzwelle', display: 'Anzeige',
      arrange: 'Fenster anordnen', device_section: 'Gerät', switch_off: 'Ausschalten', active: 'Aktiv', join: 'Beitreten',
      options: 'Optionen', layout_bar: 'Fenster ziehen · Auge blendet aus', default: 'Standard', done: 'Fertig',
      sending: 'SENDET', free: 'frei', muted: 'Stumm', talk_channel: 'Sendekanal', channel: 'Kanal',
      sw: 'KW', shortwave_state: 'Kurzwelle: ', on: 'an', off: 'aus', device_off: 'Funkgerät ausschalten',
      device_on: 'Funkgerät einschalten', nothing_saved: 'Noch nichts gespeichert.', ok: 'OK'
    }
  };

  let language = 'en';

  window.t = function (key) {
    return (TEXTS[language] && TEXTS[language][key]) || TEXTS.en[key] || key;
  };

  /* Fills every element with data-t (text), data-t-title and data-t-placeholder. */
  window.applyTexts = function (lang) {
    if (lang && TEXTS[lang]) language = lang;
    document.documentElement.lang = language;
    document.querySelectorAll('[data-t]').forEach(function (el) { el.textContent = window.t(el.dataset.t); });
    document.querySelectorAll('[data-t-title]').forEach(function (el) { el.title = window.t(el.dataset.tTitle); });
    document.querySelectorAll('[data-t-placeholder]').forEach(function (el) {
      el.placeholder = window.t(el.dataset.tPlaceholder);
    });
  };
})();
