import { useMemo, useState } from 'react'
import { t } from '../../hooks/useLocale'
import { Empty } from '../../components/ui'

export default function PaletteOptions({ groups, finish, value, fitted, onSelect }) {
  const [group, setGroup] = useState(null)

  const visible = useMemo(() => {
    return (groups ?? [])
      .filter((entry) => !group || entry.group === group)
      .map((entry) => ({
        ...entry,
        colors: entry.colors.filter((color) => !finish || color.finish === finish),
      }))
      .filter((entry) => entry.colors.length > 0)
  }, [groups, group, finish])

  return (
    <>
      <div className="te-segment mech-opts">
        <button
          className={group === null ? 'is-active' : ''}
          onClick={() => setGroup(null)}
        >
          {t('catalog.all_colors')}
        </button>
        {(groups ?? []).map((entry) => (
          <button
            key={entry.group}
            className={group === entry.group ? 'is-active' : ''}
            onClick={() => setGroup(entry.group)}
          >
            {entry.label}
          </button>
        ))}
      </div>

      {visible.map((entry) => (
        <section key={entry.group} className="mech-section">
          <span className="te-label">{entry.label}</span>
          <div className="te-segment mech-opts">
            {entry.colors.map((color) => (
              <button
                key={color.index}
                className={value?.color === color.index ? 'is-active' : ''}
                onClick={() => onSelect(color.index)}
              >
                <span>{color.label}</span>
                {fitted?.color === color.index && (
                  <span className="te-meta">{t('catalog.fitted')}</span>
                )}
              </button>
            ))}
          </div>
        </section>
      ))}

      {visible.length === 0 && <Empty icon="box" title={t('app.empty')} />}
    </>
  )
}
