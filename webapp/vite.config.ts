import react from '@vitejs/plugin-react';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  // Relative paths, so the built files work from any folder on any host.
  base: './',
  plugins: [react()],
  // The checklists and options come from ../shared.
  server: { fs: { allow: ['..'] } },
  test: { environment: 'jsdom', restoreMocks: true },
});
