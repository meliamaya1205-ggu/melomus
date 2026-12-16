import { readFileSync, writeFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

// https://vite.dev/config/
export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
    {
      name: 'melomus-offline', apply: 'build',
      writeBundle(_, bundle) {
        const files = Object.keys(bundle).filter(path => path.startsWith('assets/')).map(path => '/' + path)
        const version = createHash('sha256').update(JSON.stringify(files)).digest('hex').slice(0,12)
        writeFileSync('dist/sw.js', readFileSync('public/sw.js','utf8')
          .replace('__BUILD__', version).replace('CACHE = [', 'CACHE = [' + JSON.stringify(files).slice(1,-1) + ','))
      }
    },
  ],
  server: {
    host: '0.0.0.0',
    port: 5173,
  },
})
