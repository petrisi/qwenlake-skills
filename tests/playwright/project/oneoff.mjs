// The skill's one-off Node script (section 6), with the URL and output folder from the environment.
import { chromium } from "playwright";
const url = process.env.URL, out = process.env.OUT;
const b = await chromium.launch(); const p = await b.newPage(); await p.goto(url);
await p.screenshot({ path: `${out}/page.png`, fullPage: true }); await p.pdf({ path: `${out}/page.pdf` }); await b.close();
