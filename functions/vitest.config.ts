import {readFileSync} from "node:fs";
import {parseEnv} from "node:util";
import {defineConfig} from "vitest/config";

// Vitest runs outside the Firebase Functions runtime, so load the error messages for its workers
const projectEnv = parseEnv(readFileSync(new URL(".env.bokun-spize", import.meta.url), "utf8"));
const errorMessages = Object.fromEntries(
  Object.entries(projectEnv).filter(([name]) => name.startsWith("ERROR_")),
);

/**
 * Vitest configuration for pure scheduling tests and Firestore emulator coverage
 */
export default defineConfig({
  test: {
    // Firebase Admin and Luxon run in Node rather than a browser-like environment
    environment: "node",
    env: errorMessages,
    coverage: {
      // Measure production Functions code without counting test setup
      include: ["src/**/*.ts"],
    },
  },
});
