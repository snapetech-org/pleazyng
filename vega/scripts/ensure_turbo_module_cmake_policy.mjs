import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const policyFloor = { major: 3, minor: 17 };

function isBelowFloor(version) {
  const [major, minor] = version.split('.').map(Number);
  return major < policyFloor.major || (major === policyFloor.major && minor < policyFloor.minor);
}

export function ensureTurboModuleCmakePolicy(source) {
  const declarations = [...source.matchAll(/^\s*cmake_minimum_required\s*\(([^)]*)\)\s*$/gim)];
  if (declarations.length > 1) {
    throw new Error('Generated Vega TurboModule CMake project has multiple minimum-version declarations.');
  }
  if (declarations.length === 0) {
    if (/cmake_minimum_required\s*\(/i.test(source)) {
      throw new Error('Generated Vega TurboModule CMake version declaration has an unsupported format.');
    }
    return `cmake_minimum_required(VERSION 3.17)\n${source}`;
  }

  const [declaration] = declarations;
  const parsed = /^\s*VERSION\s+(\d+\.\d+(?:\.\d+)?)(?:\s+FATAL_ERROR)?\s*$/i.exec(declaration[1]);
  if (!parsed) {
    throw new Error('Generated Vega TurboModule CMake version declaration has an unsupported format.');
  }
  if (!isBelowFloor(parsed[1])) return source;

  const replacement = declaration[0].replace(parsed[1], '3.17');
  return source.replace(declaration[0], replacement);
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  const path = process.argv[2];
  if (!path) throw new Error('Pass the generated Vega TurboModule CMakeLists.txt path.');
  const original = await readFile(path, 'utf8');
  const updated = ensureTurboModuleCmakePolicy(original);
  if (updated !== original) await writeFile(path, updated, 'utf8');
}
