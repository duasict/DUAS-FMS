import { expect, test } from 'vitest';
import { checklists, needsApproval, options, riskLevel, riskScale } from './shared';

test('risk levels follow the operations manual', () => {
  expect([1, 4].map((r) => riskLevel(r).level)).toEqual(['low', 'low']);
  expect([5, 8].map((r) => riskLevel(r).level)).toEqual(['medium', 'medium']);
  expect([9, 25].map((r) => riskLevel(r).level)).toEqual(['high', 'high']);
});

test('every possible risk score has a level', () => {
  const scores = Array.from({ length: riskScale.max }, (_, i) => i + 1);
  for (const likelihood of scores) {
    for (const impact of scores) expect(riskLevel(likelihood * impact)).toBeDefined();
  }
});

test('a score outside the matrix is refused', () => {
  expect(() => riskLevel(0)).toThrow();
  expect(() => riskLevel(26)).toThrow();
});

test('one hazard of 9 or more needs approval', () => {
  expect(needsApproval([8, 8, 8])).toBe(false);
  expect(needsApproval([1, 9])).toBe(true);
  expect(needsApproval([])).toBe(false);
});

test('no checklist question is missing', () => {
  const counts = Object.fromEntries(
    Object.entries(checklists).map(([type, list]) => [
      type,
      list.sections.flatMap((section) => section.items).length,
    ]),
  );
  expect(counts).toEqual({
    equipment: 15,
    fit_to_fly: 15,
    preflight: 20,
    inflight: 13,
    postflight: 16,
  });
});

test('no option appears twice in a list', () => {
  for (const [name, list] of Object.entries(options)) {
    const values = list.map((option) => option.value);
    expect(new Set(values).size, name).toBe(values.length);
  }
});
