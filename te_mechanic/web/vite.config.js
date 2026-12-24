import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { resolve } from 'path'

export default defineConfig({
  plugins: [react()],
  base: './',
  resolve: {
    alias: {
      '@locales': resolve(__dirname, '../locales'),
    },
  },
  build: {
    outDir: '../html',
    emptyOutDir: true,

    // Fixed file names instead of the usual hashes.
    //
    // Otherwise Vite appends a new checksum on every build ('index-BaDUMJtL.js')
    // and 'emptyOutDir' deletes the old file. A client that still has its
    // index.html cached then asks for a file that no longer exists - and gets
    // a white page.
    //
    // In FiveM the hash brings nothing anyway: the resource is delivered fresh
    // on restart, that is the versioning.
    rollupOptions: {
      output: {
        entryFileNames: 'assets/index.js',
        chunkFileNames: 'assets/[name].js',
        assetFileNames: 'assets/[name][extname]',
      },
    },
  },
  server: {
    port: 5174,
    fs: { allow: ['..'] },
  },
})
