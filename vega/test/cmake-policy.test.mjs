import assert from 'node:assert/strict';
import test from 'node:test';

import { ensureTurboModuleCmakePolicy } from '../scripts/ensure_turbo_module_cmake_policy.mjs';

test('raises CMake 3.16 to the floor required by the Vega SDK policies', () => {
  const source = 'cmake_minimum_required(VERSION 3.16)\nproject(private_network)\n';
  assert.equal(
    ensureTurboModuleCmakePolicy(source),
    'cmake_minimum_required(VERSION 3.17)\nproject(private_network)\n',
  );
});

test('keeps a generated CMake minimum that already satisfies the Vega SDK policies', () => {
  const source = 'cmake_minimum_required(VERSION 3.20)\nproject(private_network)\n';
  assert.equal(ensureTurboModuleCmakePolicy(source), source);
});

test('adds the required CMake minimum when the SDK template omits it', () => {
  const source = 'project(private_network)\n';
  assert.equal(
    ensureTurboModuleCmakePolicy(source),
    'cmake_minimum_required(VERSION 3.17)\nproject(private_network)\n',
  );
});

test('fails closed on unknown or ambiguous generated CMake declarations', () => {
  assert.throws(
    () => ensureTurboModuleCmakePolicy('cmake_minimum_required(VERSION latest)\n'),
    /unsupported format/,
  );
  assert.throws(
    () => ensureTurboModuleCmakePolicy('cmake_minimum_required(VERSION 3.16)\ncmake_minimum_required(VERSION 3.20)\n'),
    /multiple minimum-version declarations/,
  );
});
