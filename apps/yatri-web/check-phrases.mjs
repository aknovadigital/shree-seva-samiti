// Every phrase shown on the website must exist in Gujarati and Hindi.
import fs from 'node:fs'; import path from 'node:path';
const src = path.join(import.meta.dirname, 'src'), used = new Set();
for (const f of fs.readdirSync(src, { recursive: true })) if (/\.tsx?$/.test(f) && !f.endsWith('phrases.ts')) for (const m of fs.readFileSync(path.join(src, f), 'utf8').matchAll(/\b(?:t|tx)\('((?:[^'\\]|\\.)*)'/g)) used.add(m[1].replace(/\\'/g, "'"));
const text = fs.existsSync(path.join(src, 'lib/phrases.ts')) ? fs.readFileSync(path.join(src, 'lib/phrases.ts'), 'utf8') : '';
const have = new Set([...text.matchAll(/^  ("(?:[^"\\]|\\.)*"): \[/gm)].map(m => JSON.parse(m[1])));
const lost = [...used].filter(p => !have.has(p));
if (lost.length) { console.error('Phrases without Gujarati and Hindi:\n' + lost.map(p => '  ' + p).join('\n')); process.exit(1); }
console.log(`${used.size} phrases, all in three languages`);
