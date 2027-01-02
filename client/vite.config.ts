import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), '')

  // En local (npm run dev) el backend corre en localhost:8000.
  // En Docker Compose define API_PROXY_TARGET=http://api:8000 para el servicio del cliente.
  const apiTarget = env.API_PROXY_TARGET || 'http://localhost:8000'

  return {
    plugins: [react()],
    build: {
      chunkSizeWarningLimit: 700,
      rollupOptions: {
        output: {
          manualChunks(id) {
            if (!id.includes('node_modules')) return
            if (id.includes('@stellar/stellar-sdk')) return 'vendor-stellar'
            if (id.includes('ethers') || id.includes('/buffer/')) return 'vendor-ethers'
            if (id.includes('recharts') || id.includes('/d3-')) return 'vendor-charts'
            if (id.includes('framer-motion')) return 'vendor-motion'
            if (id.includes('lucide-react')) return 'vendor-icons'
            return 'vendor-react'
          },
        },
      },
    },
    server: {
      host: '0.0.0.0',
      port: 5173,
      proxy: {
        '/api': {
          target: apiTarget,
          changeOrigin: true,
        },
      },
    },
  }
})
