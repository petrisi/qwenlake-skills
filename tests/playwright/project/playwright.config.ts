import { defineConfig, devices } from "@playwright/test";

const port = Number(process.env.APP_PORT ?? 4173);
export default defineConfig({
  testDir: "./tests",
  outputDir: process.env.PW_OUT ? `${process.env.PW_OUT}/test-results` : "test-results",
  snapshotPathTemplate: (process.env.PW_SNAPSHOTS ?? "{testDir}/__screenshots__") + "/{testFilePath}/{arg}{-projectName}{-platform}{ext}",
  timeout: 15_000,
  retries: 0,
  reporter: [["list"]],
  use: {
    baseURL: `http://127.0.0.1:${port}`,
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
  },
  // Playwright starts and stops the app server itself.
  webServer: {
    // python3 on Windows is only the Microsoft Store alias (exit 9009)
    command: `${process.platform === "win32" ? "python" : "python3"} -m http.server ${port} --bind 127.0.0.1 --directory ../app`,
    url: `http://127.0.0.1:${port}/`,
    reuseExistingServer: false,
    stdout: "ignore",
    stderr: "pipe",
  },
  projects: [{ name: "chromium", use: { ...devices["Desktop Chrome"] } }],
});
