// Started by run.mjs, which finds Playwright and builds the client.
const { join } = require('node:path');
const { defineConfig, devices } = require(join(process.env.PLAYWRIGHT, 'test'));

const root = join(__dirname, '..', '..');
const url = process.env.E2E_URL ?? 'http://127.0.0.1:4174';
module.exports = defineConfig({
  testDir: __dirname,
  outputDir: join(root, 'test-results'),
  timeout: 120_000,
  expect: { timeout: 15_000 }, // a busy machine answers late
  workers: 1, // the local backend allows few guest logins a minute, and two players share one world
  retries: 0,
  reporter: 'list',
  use: { baseURL: url, trace: 'retain-on-failure', screenshot: 'only-on-failure', serviceWorkers: 'block', locale: 'en-US' },
  webServer: process.env.E2E_URL ? undefined : {
    command: 'node node_modules/vite/bin/vite.js preview --outDir .cache/e2e --host 127.0.0.1 --port 4174 --strictPort', cwd: root, url, reuseExistingServer: false,
  },
  projects: [
    { name: 'pc', use: { viewport: { width: 1366, height: 850 } } },
    { name: 'phone', use: { ...devices['Pixel 7'], locale: 'en-US' } },
    { name: 'phone-uk', use: { ...devices['Pixel 7'], locale: 'uk-UA' }, grep: /@lang/ },
  ],
});
