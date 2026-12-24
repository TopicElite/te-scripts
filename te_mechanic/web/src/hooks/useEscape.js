import { useEffect, useRef } from 'react'

// Only the topmost window reacts to ESC, otherwise a dialog closes the panel
// below along with it. The stack holds the handles in the order the windows
// opened.
const stack = []

function onKey(event) {
  if (event.key !== 'Escape') return

  const top = stack[stack.length - 1]
  if (top) top()
}

window.addEventListener('keydown', onKey)

export function useEscape(handler) {
  const saved = useRef(handler)
  saved.current = handler

  useEffect(() => {
    const entry = () => saved.current()
    stack.push(entry)

    return () => {
      const index = stack.indexOf(entry)
      if (index >= 0) stack.splice(index, 1)
    }
  }, [])
}
