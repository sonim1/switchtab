import { bindings, defineConfig, triggers } from "cf/config";

export default defineConfig({
  worker: {
    name: "switchtab-feedback",
    entrypoint: "./worker.mjs",
    compatibilityDate: "2026-10-01",
    triggers: [triggers.fetch({ pattern: "https://switchtab.royjen.com/api/feedback", zone: "royjen.com" })],
    env: {
      EMAIL: bindings.sendEmail({ destinationAddress: "admin@royjen.com" }),
      LIMITER: bindings.rateLimit({ namespace: "851203", simple: { limit: 3, period: 60 } }),
    },
  },
});
