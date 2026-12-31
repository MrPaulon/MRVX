import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [react()],
  base: './', // served from https://cfx-nui-mrvx_core/web/dist/
  build: { target: 'chrome103' }, // the game embeds an old Chromium
})
