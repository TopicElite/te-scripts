import React from 'react'
import { createRoot } from 'react-dom/client'
import App from './App'
import { isEnvBrowser } from './hooks/useNui'
// TE UI 5 (tokens, components, fonts, TEUI) comes from index.html; own styles load after it.
import './app.css'

if (isEnvBrowser()) document.documentElement.classList.add('is-browser')

createRoot(document.getElementById('root')).render(<App />)
