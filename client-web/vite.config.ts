import { defineConfig, loadEnv } from "vite";
import solid from "vite-plugin-solid";

// In development the browser talks only to Vite (same origin), and Vite
// forwards API traffic to the Crystal server. That means no CORS setup and the
// verification link (/verify?token=...) also works through http://localhost:5173.
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), "");
  const target = env.API_PROXY_TARGET || "http://localhost:3000";
  const forward = { target, changeOrigin: true };

  return {
    plugins: [solid()],
    server: {
      port: 5173,
      proxy: {
        "/api": forward,
        "/uploads": forward,
        "/verify": forward,
      },
    },
    preview: {
      port: 5173,
      proxy: {
        "/api": forward,
        "/uploads": forward,
        "/verify": forward,
      },
    },
  };
});
