// replay.py supplies a temporary golden copy and a separate fork directory.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {pathToFileURL} from 'node:url';

const [pkg, source, dir] = process.argv.slice(2);
const {SessionManager} = await import(pathToFileURL(join(pkg, 'dist/core/session-manager.js')));
const manager = SessionManager.open(source, dir);
const kept = manager.getLeafId();
manager.appendCompaction('The sample plan is executing.', kept, 100);
const note = manager.appendCustomMessageEntry('sample-note', 'before amendment', false);
const active = manager.appendContextEdit(note, {content: 'after amendment'});
manager.branch(kept);
const sibling = manager.appendCustomEntry('plan-mode', {enabled: false, executing: false, todos: []});
const original = readFileSync(source, 'utf8');
assert.equal(JSON.parse(original.trimEnd().split('\n').at(-1)).id, sibling);
const fork = manager.createBranchedSession(active);
const reopened = SessionManager.open(fork);
assert.equal(reopened.getLeafId(), active);
assert.equal(reopened.getEntry(sibling), undefined);
const projected = reopened.buildSessionContext().messages;
assert.equal(projected.find(m => m.customType === 'sample-note')?.content, 'after amendment');
assert.equal(readFileSync(source, 'utf8'), original);
