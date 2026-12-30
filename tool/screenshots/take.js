// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// SPDX-License-Identifier: GPL-3.0-or-later
// Licensed under the GNU General Public License, version 3 or (at your
// option) any later version. See LICENSE.
//
// Takes the screenshots of Kancil that the README and F-Droid show, in the
// browser, at the size of a common phone (412 x 892 dp, at 2x).
//
//   flutter build web -t tool/screenshots/main.dart --no-web-resources-cdn
//   (cd build/web && python3 -m http.server 8765) &
//   node tool/screenshots/take.js
//
// Needs Playwright. Taps go to fixed places, so check the pictures after
// changing the layout.
const { chromium } = require('playwright');
const path = require('path');

const out =
  process.argv[2] ?? 'fastlane/metadata/android/en-US/images/phoneScreenshots';
const url = 'http://localhost:8765/';

// Named by their place in the store listing.
const shots = {
  // The home screen.
  1: [],
  // Opens the trip note and puts the cursor in a table cell.
  2: [{ tap: [200, 565], wait: 2500 }, { tap: [215, 328] }],
  // Searching for batik.
  3: [{ tap: [331, 32] }, { type: 'batik', wait: 2500 }],
  // The ⋮ menu, then Back up and restore.
  4: [{ tap: [372, 32] }, { tap: [276, 44], wait: 2500 }],
};

(async () => {
  const browser = await chromium.launch();
  for (const [name, steps] of Object.entries(shots)) {
    // A new page each time starts from the sample notes again.
    const page = await browser.newPage({
      viewport: { width: 412, height: 892 },
      deviceScaleFactor: 2,
    });
    await page.goto(url);
    await page.waitForTimeout(6000);
    for (const step of steps) {
      if (step.tap) await page.mouse.click(...step.tap);
      if (step.type) await page.keyboard.type(step.type, { delay: 40 });
      await page.waitForTimeout(step.wait ?? 1500);
    }
    await page.screenshot({ path: path.join(out, `${name}.png`) });
    await page.close();
  }
  await browser.close();
})();
