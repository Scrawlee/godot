// The addon in a real web export: `GODOT=/path/to/godot node test/run.mjs`
// (Godot 4.3 or newer, with its web export templates installed, and
// Playwright with Chromium). It builds a project from test/ and the addon,
// checks the run outside a browser (everything `unavailable`), exports it
// for the web (single-threaded, as Scrawlee's player needs), then runs it in
// two Chromium tabs against the local mode of the scrawlee package: the one
// www.scrawlee.com serves, or a build of it (SCRAWLEE_SDK_DIST=<SDK>/dist/cdn).

import { createServer } from 'node:http';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';

const godot = process.env.GODOT;
if (!godot) {
	console.error('Set GODOT to the Godot 4 binary.');
	process.exit(2);
}
const { chromium } = createRequire(import.meta.url)('playwright');
const root = fileURLToPath(new URL('../', import.meta.url));
const dir = mkdtempSync(join(tmpdir(), 'scrawlee-godot-'));
cpSync(join(root, 'test'), dir, { recursive: true, filter: (src) => !src.endsWith('.gdignore') });
cpSync(join(root, 'addons'), join(dir, 'addons'), { recursive: true });

// The package, built or as Scrawlee serves it.
const sdk = {};
for (const name of ['v1.js', 'v1-local.js']) {
	sdk[name] = process.env.SCRAWLEE_SDK_DIST
		? readFileSync(join(process.env.SCRAWLEE_SDK_DIST, name))
		: Buffer.from(await (await fetch(`https://www.scrawlee.com/sdk/${name}`)).arrayBuffer());
}

const run = (args) => execFileSync(godot, ['--headless', '--path', dir, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], timeout: 300_000 });
run(['--editor', '--quit']); // imports the project and registers the classes

// Outside a browser: nothing connects.
const native = run([]).split('\n').filter((l) => l.startsWith('SCRAWLEE_TEST'));
assert.deepEqual(native.map((l) => l.split(' ').slice(1, 3).join(' ')), ['start ok', 'unavailable ok']);

// The web export, with scrawlee.yml copied next to the page by the addon.
const build = join(dir, 'build');
mkdirSync(build);
run(['--export-release', 'Web', join(build, 'index.html')]);
assert.ok(existsSync(join(build, 'scrawlee.yml')), 'the export plugin copies scrawlee.yml');

const types = { html: 'text/html', js: 'text/javascript', wasm: 'application/wasm', png: 'image/png', yml: 'text/yaml' };
const server = createServer((req, res) => {
	let p = new URL(req.url, 'http://x').pathname;
	if (p === '/') p = '/index.html';
	try {
		const body = p.startsWith('/sdk/') ? sdk[p.slice(5)] : readFileSync(join(build, p.slice(1)));
		if (!body) throw new Error('not found');
		res.writeHead(200, { 'content-type': types[p.split('.').pop()] ?? 'application/octet-stream' }).end(body);
	} catch {
		res.writeHead(404).end();
	}
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const url = `http://localhost:${server.address().port}/`;

const browser = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader'] });
const ctx = await browser.newContext();
const lines = { a: [], b: [] };
const pages = {};
const errors = [];
for (const role of ['a', 'b']) {
	const p = await ctx.newPage();
	pages[role] = p;
	p.on('console', (m) => {
		if (m.text().startsWith('SCRAWLEE_TEST')) lines[role].push(m.text());
	});
	p.on('pageerror', (e) => errors.push(`${role}: ${e.message}`));
}
const until = async (p, cond, what) => {
	for (let i = 0; i < 300; i++) {
		if (cond()) return;
		await p.waitForTimeout(100);
	}
	throw new Error(`timed out waiting for ${what}:\n${[...lines.a, ...lines.b].join('\n')}`);
};
// The local stand-in for the consent panel, answered when it shows.
const consent = async (p) => {
	const c = p.locator('[data-scrawlee-local] >> text=Continue');
	await c.waitFor({ timeout: 30_000 });
	await c.click();
};
const has = (role, s) => lines[role].some((l) => l.includes(s));

await pages.a.goto(`${url}?role=a`);
await consent(pages.a);
await until(pages.a, () => has('a', 'waiting_for_b'), 'a in the room');
await pages.b.goto(`${url}?role=b`);
await consent(pages.b);
await until(pages.a, () => has('a', ' done ') && has('b', ' done '), 'both tabs to finish');

const all = [...lines.a, ...lines.b];
const failed = all.filter((l) => l.includes(' FAIL'));
assert.deepEqual(failed, [], failed.join('\n'));
assert.deepEqual(errors, []);
await browser.close();
server.close();
rmSync(dir, { recursive: true, force: true });
console.log(`addon: ${all.length} checks passed`);
