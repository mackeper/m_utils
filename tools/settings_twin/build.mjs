// Packs the addon's Lua, wow.lua and page.html into docs/settings.html, one file that needs no server.
// Run from anywhere: node tools/settings_twin/build.mjs
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const here = fileURLToPath(new URL('.', import.meta.url)), root = fileURLToPath(new URL('../..', import.meta.url));
const read = path => readFileSync(path, 'utf8');
const lua = read(root + 'm_utils.toc').split(/\r?\n/).filter(line => /^[^#].*\.lua$/.test(line)).map(line => line.replace(/\\/g, '/'));
const files = [['wow.lua', read(here + 'wow.lua')], ...lua.map(name => [name, read(root + name)])];
const art = Object.fromEntries(['AggroChevron', ...['', 4, 6, 8, 10].flatMap(slots => ['WheelBackground' + slots, 'WheelHighlight' + slots])].map(name => [name, 'data:image/png;base64,'
  + execFileSync('magick', [`${root}Textures/${name}.tga`, '-resize', '256x256>', 'png:-'], { maxBuffer: 1e8 }).toString('base64')]));
const data = JSON.stringify({ files, art }).replace(/</g, '\\u003c');
// Fengari 0.1.4 is the Lua 5.3 engine (MIT, see fengari-LICENSE).
// Its literal U+FFFD characters are valid, but look like broken text to artifact publishing.
const engine = read(here + 'fengari-web.js').replace(/\uFFFD/g, '\\uFFFD');
const bundle = `<!--\nFengari\n${read(here + 'fengari-LICENSE')}-->\n<script>${engine}</script>\n<script>window.TWIN=${data}</script>`;
const page = read(here + 'page.html').replace('/*BUNDLE*/', () => bundle);
writeFileSync(root + 'docs/settings.html', page);
console.log(`docs/settings.html: ${(page.length / 1024).toFixed(0)} KB, ${lua.length} addon files`);
