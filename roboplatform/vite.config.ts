import tailwindcss from '@tailwindcss/vite';
import react from '@vitejs/plugin-react';
import path from 'path';
import {defineConfig, loadEnv} from 'vite';
import { VitePWA } from 'vite-plugin-pwa';

export default defineConfig(({mode}) => {
  const env = loadEnv(mode, '.', '');
  return {
    plugins: [
      react(),
      tailwindcss(),
      VitePWA({
        registerType: 'autoUpdate',
        manifest: {
          name: 'RoboPlatform',
          short_name: 'RoboPlatform',
          description: 'Universal Robotics Operations Platform',
          theme_color: '#1e1e24',
          background_color: '#121215',
          display: 'standalone',
          icons: [
            {
              src: '/icon-192x192.png',
              sizes: '192x192',
              type: 'image/png'
            },
            {
              src: '/icon-512x512.png',
              sizes: '512x512',
              type: 'image/png'
            }
          ]
        },
        devOptions: {
          enabled: true
        }
      })
    ],
    define: {
      'process.env.GEMINI_API_KEY': JSON.stringify(env.GEMINI_API_KEY),
    },
    resolve: {
      alias: {
        '@': path.resolve(__dirname, '.'),
      },
    },
    server: {
      // HMR is disabled in AI Studio via DISABLE_HMR env var.
      // Do not modifyâ€”file watching is disabled to prevent flickering during agent edits.
      hmr: process.env.DISABLE_HMR !== 'true',
      proxy: {
        '/projects': 'http://127.0.0.1:8000',
        '/runtime': 'http://127.0.0.1:8000',
        '/workflow': 'http://127.0.0.1:8000',
        '/camera': 'http://127.0.0.1:8000',
        '/simulation': 'http://127.0.0.1:8000',
        '/health': 'http://127.0.0.1:8000',
        '/ws': {
          target: 'http://127.0.0.1:8000',
          ws: true,
        }
      }
    },
  };
});
