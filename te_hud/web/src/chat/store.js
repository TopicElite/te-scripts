import { createStore, useStore } from '../store/createStore'
import { renderMessage } from './format'
import { timeNow } from '../hud/datetime'

/**
 * State of the chat, outside of React like the HUD store. Lua sends it as
 * `{ action: 'chat', op, ... }` (web/NUI-CONTRACT.md, section 9); bridge.js
 * hands those to handleChat.
 *
 * Messages are rendered to HTML once on arrival, not on every render: a full
 * window is 100 lines and the input renders on every key.
 */
export const DEFAULT_CONFIG = { on: false, maxLength: 256, maxMessages: 100, fadeSeconds: 10, timestamps: false }

export const chat = createStore({
  config: DEFAULT_CONFIG,
  messages: [],
  templates: {},
  suggestions: {},
  commands: [],
  open: false,
  hidden: false,
  // performance.now() of the last message, for fading (Chat.jsx)
  lastAt: 0,
})

export function useChat(selector) {
  return useStore(chat, selector)
}

let seq = 0

export function addMessage(message) {
  const s = chat.get()
  const entry = { id: ++seq, time: timeNow(), ...renderMessage(message, s.templates) }
  const max = Math.max(10, Number(s.config.maxMessages) || 100)
  const list = s.messages.length >= max ? s.messages.slice(s.messages.length - max + 1) : s.messages.slice()
  list.push(entry)
  chat.set({ messages: list, lastAt: performance.now() })
}

function addSuggestions(list) {
  if (!Array.isArray(list) || !list.length) return
  const next = { ...chat.getKey('suggestions') }
  list.forEach((entry) => {
    if (entry && typeof entry.name === 'string') next[entry.name] = entry
  })
  chat.set({ suggestions: next })
}

function cleanConfig(config) {
  return { ...DEFAULT_CONFIG, ...(config && typeof config === 'object' ? config : {}) }
}

const OPS = {
  sync(msg) {
    const suggestions = {}
    ;(Array.isArray(msg.suggestions) ? msg.suggestions : []).forEach((entry) => {
      if (entry && typeof entry.name === 'string') suggestions[entry.name] = entry
    })
    chat.set({
      config: cleanConfig(msg.config),
      templates: msg.templates && typeof msg.templates === 'object' ? msg.templates : {},
      suggestions,
      commands: Array.isArray(msg.commands) ? msg.commands : [],
      hidden: !!msg.hidden,
    })
    if (!msg.config || !msg.config.on) chat.set({ open: false })
  },
  message(msg) {
    addMessage(msg.message)
  },
  template(msg) {
    if (typeof msg.id === 'string' && typeof msg.html === 'string') {
      chat.set({ templates: { ...chat.getKey('templates'), [msg.id]: msg.html } })
    }
  },
  suggest(msg) {
    addSuggestions(msg.list)
  },
  unsuggest(msg) {
    const next = { ...chat.getKey('suggestions') }
    delete next[msg.name]
    chat.set({ suggestions: next })
  },
  commands(msg) {
    chat.set({ commands: Array.isArray(msg.list) ? msg.list : [] })
  },
  clear() {
    chat.set({ messages: [] })
  },
  hidden(msg) {
    chat.set({ hidden: !!msg.on })
  },
  open() {
    chat.set({ open: true })
  },
  close() {
    chat.set({ open: false })
  },
}

export function handleChat(msg) {
  const op = OPS[msg.op]
  if (op) op(msg)
}

/** The config part of the answer to 'ready' (client/core/nui.lua). */
export function setChatConfig(config) {
  if (config) chat.set({ config: cleanConfig(config) })
}
