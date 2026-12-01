import { execSync } from 'node:child_process';
import { existsSync, readdirSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import type { Device } from '@mobilewright/core';
import { test as mobileTest } from '@mobilewright/test';

export { expect } from '@mobilewright/test';

export const BUNDLE_ID = 'dev.echohello.BetterFit';
export const LAUNCH_ARGS = ['UI_TESTING', 'DEMO_MODE'];

export const test = mobileTest.extend<{ deviceKitReady: void }>({
  deviceKitReady: [
    async ({ device }, use) => {
      for (const attempt of [1, 2]) {
        try {
          await device.getForegroundApp();
          break;
        } catch (error) {
          const readinessTimedOut = error instanceof Error && (
            error.message.includes('timed out waiting for WebDriverAgent to be ready') ||
            (error.message.startsWith('read from daemon: read frame: read unix') &&
              error.message.endsWith(': i/o timeout'))
          );
          if (attempt === 1 && readinessTimedOut) {
            console.warn(`Retrying DeviceKit on ${device.id} after a readiness timeout: ${error.message}`);
            continue;
          }
          throw new Error(`Could not initialise DeviceKit on ${device.id} before launching ${BUNDLE_ID}`, {
            cause: error,
          });
        }
      }
      await use();
    },
    // DeviceKit startup can minimise the foreground app and take long enough
    // to consume the workout test's budget. Start it before the test body.
    { auto: true, timeout: 150_000 },
  ],
});

/**
 * Newest built BetterFitApp.app across DerivedData folders.
 * Build it first: `mise run ios:build:dev`.
 */
export function findBuiltApp(): string {
  const root = join(homedir(), 'Library/Developer/Xcode/DerivedData');
  if (!existsSync(root)) throw new Error('No DerivedData — run `mise run ios:build:dev` first.');
  let newest: { path: string; mtime: number } | undefined;
  for (const dir of readdirSync(root)) {
    if (!dir.startsWith('BetterFit')) continue;
    const app = join(root, dir, 'Build/Products/Debug-iphonesimulator/BetterFitApp.app');
    if (!existsSync(app)) continue;
    const mtime = statSync(app).mtimeMs;
    if (!newest || mtime > newest.mtime) newest = { path: app, mtime };
  }
  if (!newest) throw new Error('No built BetterFitApp.app found — run `mise run ios:build:dev` first.');
  return newest.path;
}

/**
 * Fresh app instance per test: uninstall (pristine demo data), install the
 * current build, launch with the same args the XCUITest suite uses.
 */
export async function resetAndLaunch(device: Device): Promise<void> {
  const app = findBuiltApp();
  const udid = device.id;

  execSync(`xcrun simctl uninstall "${udid}" ${BUNDLE_ID} || true`, { stdio: 'ignore' });
  execSync(`xcrun simctl install "${udid}" "${app}"`, { stdio: 'ignore' });

  execSync(`xcrun simctl launch "${udid}" ${BUNDLE_ID} ${LAUNCH_ARGS.join(' ')}`, {
    stdio: 'ignore',
  });

  // expect.poll() is not available in @mobilewright/test's expect — poll manually.
  // First launch after a fresh install can be slow on a loaded simulator.
  const deadline = Date.now() + 60_000;
  let lastPackage: string | undefined;
  let lastQueryError: string | undefined;
  let successfulQueries = 0;
  for (;;) {
    try {
      const { bundleId: packageName } = await device.getForegroundApp();
      if (packageName === BUNDLE_ID) return;
      successfulQueries += 1;
      lastPackage = packageName || lastPackage;
    } catch (error) {
      lastQueryError = (error instanceof Error ? error.message : String(error)).trim();
    }
    if (Date.now() > deadline) {
      throw new Error(
        `${BUNDLE_ID} was not observed in the foreground on ${udid} within 60 seconds\n` +
          `Successful foreground queries: ${successfulQueries}\n` +
          `Last foreground package observed: ${lastPackage ?? 'none'}\n` +
          `Last foreground query error: ${lastQueryError ?? 'none'}`,
      );
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
}
