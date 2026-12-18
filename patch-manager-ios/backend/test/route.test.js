import test from 'node:test';
import assert from 'node:assert/strict';
import { isSafeRelativeRoute } from '../src/route.js';

test('accepts normal relative package routes', () => {
  assert.equal(isSafeRelativeRoute('files/patch.bin'), true);
  assert.equal(isSafeRelativeRoute('assets/v2/config.json'), true);
  assert.equal(isSafeRelativeRoute('  data/settings.plist  '), true);
});

test('rejects absolute and traversal routes', () => {
  for (const route of ['/private/file', '../file', 'assets/../file', 'assets/./file', 'assets\\file']) {
    assert.equal(isSafeRelativeRoute(route), false, `expected rejection for ${route}`);
  }
});

test('rejects empty path segments and control characters', () => {
  assert.equal(isSafeRelativeRoute('assets//file'), false);
  assert.equal(isSafeRelativeRoute('assets/\nfile'), false);
  assert.equal(isSafeRelativeRoute(''), false);
  assert.equal(isSafeRelativeRoute('x'.repeat(1025)), false);
});
