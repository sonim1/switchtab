#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

node - "$PROJECT_ROOT/package.json" "$PROJECT_ROOT/package-lock.json" <<'NODE'
const fs = require('node:fs');
const assert = require('node:assert/strict');

const packageJson = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const packageLock = JSON.parse(fs.readFileSync(process.argv[3], 'utf8'));
const wranglerLock = packageLock.packages?.['node_modules/wrangler'];
const sharpLock = packageLock.packages?.['node_modules/sharp'];
const undiciLock = packageLock.packages?.['node_modules/undici'];
const wsLock = packageLock.packages?.['node_modules/ws'];

assert.equal(packageJson.private, true, 'package.json must be private');
assert.equal(packageJson.devDependencies?.wrangler, '4.122.0', 'package.json must pin Wrangler to 4.122.0');
assert.equal(packageJson.overrides?.sharp, '0.35.5', 'package.json must override sharp to patched 0.35.5');
assert.equal(packageJson.overrides?.undici, '7.30.1', 'package.json must override undici to patched 7.30.1');
assert.equal(packageJson.overrides?.ws, '8.23.0', 'package.json must override ws to patched 8.23.0');
assert.equal(packageLock.packages?.['']?.devDependencies?.wrangler, '4.122.0', 'package-lock root must pin Wrangler to 4.122.0');
assert.ok(wranglerLock, 'package-lock must contain node_modules/wrangler');
assert.equal(wranglerLock.version, '4.122.0', 'locked Wrangler version must be 4.122.0');
assert.equal(wranglerLock.resolved, 'https://registry.npmjs.org/wrangler/-/wrangler-4.122.0.tgz', 'locked Wrangler resolved URL is incorrect');
assert.equal(typeof wranglerLock.integrity, 'string', 'locked Wrangler integrity must be a string');
assert.ok(wranglerLock.integrity.length > 0, 'locked Wrangler integrity must be non-empty');
assert.match(wranglerLock.integrity, /^sha512-/, 'locked Wrangler integrity must begin with sha512-');
assert.ok(sharpLock, 'package-lock must contain node_modules/sharp');
assert.equal(sharpLock.version, '0.35.5', 'locked sharp version must be patched 0.35.5');
assert.equal(sharpLock.resolved, 'https://registry.npmjs.org/sharp/-/sharp-0.35.5.tgz', 'locked sharp resolved URL is incorrect');
assert.equal(typeof sharpLock.integrity, 'string', 'locked sharp integrity must be a string');
assert.match(sharpLock.integrity, /^sha512-/, 'locked sharp integrity must begin with sha512-');
assert.ok(undiciLock, 'package-lock must contain node_modules/undici');
assert.equal(undiciLock.version, '7.30.1', 'locked undici version must be patched 7.30.1');
assert.equal(undiciLock.resolved, 'https://registry.npmjs.org/undici/-/undici-7.30.1.tgz', 'locked undici resolved URL is incorrect');
assert.equal(typeof undiciLock.integrity, 'string', 'locked undici integrity must be a string');
assert.match(undiciLock.integrity, /^sha512-/, 'locked undici integrity must begin with sha512-');
assert.equal(wsLock?.version, '8.23.0', 'locked ws version must be patched 8.23.0');
assert.equal(wsLock.resolved, 'https://registry.npmjs.org/ws/-/ws-8.23.0.tgz', 'locked ws resolved URL is incorrect');
assert.match(wsLock.integrity, /^sha512-/, 'locked ws integrity must begin with sha512-');
NODE

ignore_source="$(git -C "$PROJECT_ROOT" check-ignore -v node_modules/)"
if [[ "$ignore_source" != .gitignore:* ]]; then
  printf 'node_modules must be ignored by .gitignore, got: %s\n' "$ignore_source" >&2
  exit 1
fi

echo "release tooling contract tests passed"
