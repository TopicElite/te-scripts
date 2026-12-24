import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { resolve } from "path";

export default defineConfig({
  plugins: [react()],
  base: "./",
  resolve: {
    alias: {
      // Texts live in ../locales (shared with the Lua side), see useLocale.js.
      "@locales": resolve(__dirname, "../locales"),
    },
  },
  build: {
    outDir: "../html",
    emptyOutDir: true,
  },
  server: {
    port: 5173,
    // The locales folder lies outside of web/.
    fs: { allow: [".."] },
  },
});
