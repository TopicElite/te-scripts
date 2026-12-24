import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  base: './',
  build: {
    outDir: '../html',
    emptyOutDir: true,
    // FiveM's CEF is on Chromium 103: no :has(), no CSS nesting, no oklch().
    target: 'chrome103',
    cssTarget: 'chrome103',
    // Fixed file names instead of hashes, as in te_mechanic: a client with a
    // cached index.html would otherwise ask for files the next build has
    // deleted.
    rollupOptions: {
      output: {
        entryFileNames: 'assets/index.js',
        chunkFileNames: 'assets/[name].js',
        assetFileNames: 'assets/[name][extname]',
      },
    },
  },
  server: { port: 5176 },
})
