import { defineConfig } from 'vite'

/**
 * One classic script that sets globalThis.ilchonCoreReady (core_js/src/entry.ts).
 * The Flutter web app and its browser tests load this file; it is generated, not committed.
 * Run `pnpm build:core-js`; the output folder is set by CORE_JS_OUT (default: apps/ilchon_web/test).
 */
export default defineConfig({
  root: import.meta.dirname,
  publicDir: false,
  build: {
    target: 'es2022',
    outDir: process.env.CORE_JS_OUT ?? '../apps/ilchon_web/test',
    emptyOutDir: false,
    lib: { entry: 'src/entry.ts', formats: ['iife'], name: 'ilchonCore', fileName: () => 'core_js.js' },
    rollupOptions: { output: { inlineDynamicImports: true } },
  },
})
