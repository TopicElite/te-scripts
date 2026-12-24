Tablet.panes({ root: '.nt', master: '.nt-side', detail: '.nt-main', open: '.nt-item, .nt-new', empty: '.nt-empty', back: () => Tablet.t('ui_notes_title') });
Tablet.shareable({ name: () => Tablet.t('ui_notes_note'), item: '.nt-main', host: '.nt-bar', titleField: '[data-title]', note: '[data-text]' });
App.on((data) => {
  const note = data && data.note;
  if (!note) return;
  let tries = 0;
  const open = () => {
    const btn = document.querySelector('.nt [data-act="new"]');
    if (!btn) { tries += 1; if (tries < 25) setTimeout(open, 250); return; }
    btn.click();
    setTimeout(() => {
      const set = (sel, value) => { const el = document.querySelector(sel); if (el && value) { el.value = String(value); el.dispatchEvent(new Event('input', { bubbles: true })); } };
      set('.nt [data-title]', String(note.title || '').slice(0, 50));
      set('.nt [data-text]', String(note.text || '').slice(0, 10000));
    }, 80);
  };
  open();
});
