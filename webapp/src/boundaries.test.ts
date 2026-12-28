import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join, relative, resolve, sep } from 'node:path';
import { expect, test } from 'vitest';

const src = resolve(__dirname);

// The part of the app a file belongs to: "core", "app" or "modules/<name>".
function areaOf(file: string): string {
  const [top = '', name = ''] = relative(src, file).split(sep);
  return top === 'modules' ? `modules/${name}` : top;
}

function mayUse(from: string, to: string): boolean {
  if (from === to || to === 'core') return true;
  return from !== 'core' && !from.startsWith('modules/');
}

test('a module only uses itself and core', () => {
  const files = readdirSync(src, { recursive: true, encoding: 'utf8' })
    .filter((file) => /\.tsx?$/.test(file))
    .map((file) => join(src, file));
  const broken: string[] = [];
  for (const file of files) {
    const text = readFileSync(file, 'utf8');
    for (const [, path = ''] of text.matchAll(/(?:from|import)\s*\(?\s*['"](\.[^'"]*)['"]/g)) {
      const target = resolve(dirname(file), path);
      if (!target.startsWith(src + sep)) continue;
      if (!mayUse(areaOf(file), areaOf(target))) {
        broken.push(`${relative(src, file)} uses ${relative(src, target)}`);
      }
    }
  }
  expect(files.length).toBeGreaterThan(5);
  expect(broken).toEqual([]);
});

test('the rule itself', () => {
  expect(mayUse('modules/flight', 'core')).toBe(true);
  expect(mayUse('app', 'modules/flight')).toBe(true);
  expect(mayUse('modules/flight', 'modules/planning')).toBe(false);
  expect(mayUse('modules/flight', 'app')).toBe(false);
  expect(mayUse('core', 'modules/flight')).toBe(false);
});
