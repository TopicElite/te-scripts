import { useEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { Glyph } from './parts'
import { t } from '../i18n'

/**
 * Select field in the v4 style, for one or several values.
 *
 * Replaces the native <select>: its list is drawn by the browser itself, light
 * and in the system font, and in FiveM's CEF at a spot that does not match
 * the window.
 *
 * The list hangs on <body> through a portal and is `position: fixed`. Inside
 * the window it would be cut off by the scrolling form.
 *
 * Keyboard: the focus stays on the field (or in the search field). Arrows move
 * the highlight, Enter picks, ESC closes only the list, a letter jumps to the
 * first matching entry, Backspace clears a clearable field.
 */
function rootFontSize() {
  return parseFloat(getComputedStyle(document.documentElement).fontSize) || 16
}

export default function Select({
  id,
  fieldIndex,
  options,
  value,
  multiple = false,
  onChange,
  placeholder,
  disabled = false,
  invalid = false,
  searchable = false,
  clearable = false,
  max,
}) {
  const [open, setOpen] = useState(false)
  const [cursor, setCursor] = useState(0)
  const [query, setQuery] = useState('')
  const [place, setPlace] = useState(null)

  const trigger = useRef(null)
  const menu = useRef(null)
  const search = useRef(null)

  const chosen = multiple ? (Array.isArray(value) ? value : []) : value
  const isChosen = (option) => (multiple ? chosen.indexOf(option.value) !== -1 : chosen === option.value)
  const empty = multiple ? chosen.length === 0 : chosen === null || chosen === undefined || chosen === ''

  const needle = query.trim().toLowerCase()
  const visible = needle
    ? options.filter((option) => option.label.toLowerCase().indexOf(needle) !== -1)
    : options

  function measure() {
    const rect = trigger.current.getBoundingClientRect()
    const rem = rootFontSize()
    const wanted = 15 * rem
    const gap = 6
    const below = window.innerHeight - rect.bottom - gap - 12
    const above = rect.top - gap - 12
    const up = below < Math.min(wanted, 9 * rem) && above > below

    setPlace({
      left: rect.left,
      width: rect.width,
      top: up ? undefined : rect.bottom + gap,
      bottom: up ? window.innerHeight - rect.top + gap : undefined,
      maxHeight: Math.max(6 * rem, Math.min(wanted, up ? above : below)),
      up,
    })
  }

  function show() {
    if (disabled) return
    measure()
    setQuery('')
    setCursor(Math.max(0, options.findIndex(isChosen)))
    setOpen(true)
  }

  function hide(refocus) {
    setOpen(false)
    if (refocus && trigger.current) trigger.current.focus()
  }

  function choose(option) {
    if (!option) return

    if (!multiple) {
      onChange(option.value)
      hide(true)
      return
    }

    if (isChosen(option)) {
      onChange(chosen.filter((entry) => entry !== option.value))
    } else if (!max || chosen.length < max) {
      onChange(chosen.concat([option.value]))
    }
  }

  // Click outside, scrolling of the form or a new window size: otherwise the
  // list would stand at the old spot.
  useEffect(() => {
    if (!open) return undefined

    function onDown(event) {
      const inMenu = menu.current && menu.current.contains(event.target)
      const inTrigger = trigger.current && trigger.current.contains(event.target)
      if (!inMenu && !inTrigger) hide(false)
    }

    function onScroll(event) {
      if (menu.current && menu.current.contains(event.target)) return
      hide(false)
    }

    function onResize() {
      hide(false)
    }

    document.addEventListener('mousedown', onDown, true)
    window.addEventListener('scroll', onScroll, true)
    window.addEventListener('resize', onResize)

    if (searchable && search.current) search.current.focus()

    return () => {
      document.removeEventListener('mousedown', onDown, true)
      window.removeEventListener('scroll', onScroll, true)
      window.removeEventListener('resize', onResize)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  useEffect(() => {
    if (!open || !menu.current) return
    const node = menu.current.querySelector(`[data-option="${cursor}"]`)
    if (node) node.scrollIntoView({ block: 'nearest' })
  }, [open, cursor])

  function onKeyDown(event) {
    const key = event.key

    if (!open) {
      if (key === 'ArrowDown' || key === 'ArrowUp' || key === 'Enter' || key === ' ') {
        event.preventDefault()
        show()
      } else if ((key === 'Backspace' || key === 'Delete') && clearable && !empty) {
        event.preventDefault()
        onChange(multiple ? [] : null)
      }
      return
    }

    if (key === 'Escape') {
      // preventDefault tells the dialog that this key is used up: ESC first
      // closes the list, then the window.
      event.preventDefault()
      hide(true)
    } else if (key === 'Tab') {
      hide(false)
    } else if (key === 'ArrowDown') {
      event.preventDefault()
      setCursor((index) => Math.min(visible.length - 1, index + 1))
    } else if (key === 'ArrowUp') {
      event.preventDefault()
      setCursor((index) => Math.max(0, index - 1))
    } else if (key === 'Home') {
      event.preventDefault()
      setCursor(0)
    } else if (key === 'End') {
      event.preventDefault()
      setCursor(Math.max(0, visible.length - 1))
    } else if (key === 'Enter' || (key === ' ' && !searchable)) {
      event.preventDefault()
      choose(visible[cursor])
    } else if (!searchable && key.length === 1) {
      const letter = key.toLowerCase()
      const index = visible.findIndex((option) => option.label.toLowerCase().startsWith(letter))
      if (index !== -1) setCursor(index)
    }
  }

  let text = placeholder || t('surfaces.select.placeholder')
  if (!empty) {
    if (multiple) {
      text = options.filter(isChosen).map((option) => option.label).join(', ')
    } else {
      const match = options.find(isChosen)
      text = match ? match.label : String(chosen)
    }
  }

  const classes = ['te-field', 'te-field--select', 'sf-select']
  if (invalid) classes.push('te-field--invalid')
  if (open) classes.push('is-open')

  return (
    <>
      <button
        type="button"
        id={id}
        ref={trigger}
        data-field={fieldIndex}
        className={classes.join(' ')}
        disabled={disabled}
        aria-haspopup="listbox"
        aria-expanded={open}
        onClick={() => (open ? hide(false) : show())}
        onKeyDown={onKeyDown}
      >
        <span className={`sf-select__value ${empty ? 'is-empty' : ''}`}>{text}</span>
        {clearable && !empty && !disabled ? (
          <span
            className="sf-select__clear"
            title={t('surfaces.select.clear')}
            onMouseDown={(event) => event.preventDefault()}
            onClick={(event) => {
              event.stopPropagation()
              onChange(multiple ? [] : null)
            }}
          >
            <Glyph name="close" />
          </span>
        ) : null}
        <Glyph name="down" className="sf-select__chevron" />
      </button>

      {open && place ? createPortal(
        <div
          ref={menu}
          className={`te-dropdown__menu sf-dropdown ${place.up ? 'sf-dropdown--up' : ''}`}
          style={{
            left: place.left,
            width: place.width,
            top: place.top,
            bottom: place.bottom,
            maxHeight: place.maxHeight,
          }}
        >
          {searchable ? (
            <div className="sf-dropdown__search">
              <input
                ref={search}
                value={query}
                placeholder={t('surfaces.select.search')}
                aria-label={t('surfaces.select.searchLabel')}
                onChange={(event) => {
                  setQuery(event.target.value)
                  setCursor(0)
                }}
                onKeyDown={onKeyDown}
              />
            </div>
          ) : null}

          <div className="sf-dropdown__list" role="listbox" aria-multiselectable={multiple}>
            {visible.map((option, index) => {
              const selected = isChosen(option)
              const blocked = multiple && !selected && Boolean(max) && chosen.length >= max
              const itemClasses = ['te-dropdown__item']
              if (selected) itemClasses.push('is-selected')
              if (index === cursor) itemClasses.push('is-active')
              if (blocked) itemClasses.push('is-blocked')

              return (
                <div
                  key={String(option.value)}
                  role="option"
                  aria-selected={selected}
                  data-option={index}
                  className={itemClasses.join(' ')}
                  onMouseEnter={() => setCursor(index)}
                  // The focus stays on the field, otherwise the keys would get lost.
                  onMouseDown={(event) => event.preventDefault()}
                  onClick={() => choose(option)}
                >
                  <Glyph name="check" />
                  <span className="sf-dropdown__label">{option.label}</span>
                </div>
              )
            })}

            {visible.length === 0 ? (
              <div className="sf-dropdown__empty">
                {options.length === 0 ? t('surfaces.select.empty') : t('surfaces.select.noMatch', { query: query.trim() })}
              </div>
            ) : null}
          </div>
        </div>,
        document.body,
      ) : null}
    </>
  )
}
