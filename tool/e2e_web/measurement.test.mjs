import assert from 'node:assert/strict';
import test from 'node:test';
import { conversationResult, compareRelayEvents, measureChatFrames, measureOfferFrames, partialConversationResult } from './measurement.mjs';
import { EventFrames } from './wire.mjs';

test('conversation measurement detects loss, duplicates, unexpected lines and wrong order', () => {
  const expected = ['m-001', 'm-002', 'm-003'];
  assert.deepEqual(conversationResult(expected, expected), { lines: 3, lost: [], duplicates: [], unexpected: [], ordered: true });
  const result = conversationResult(expected, ['m-003', 'm-001', 'm-001', 'm-004']);
  assert.deepEqual(result.lost, ['m-002']);
  assert.deepEqual(result.duplicates, ['m-001']);
  assert.deepEqual(result.unexpected, ['m-004']);
  assert.equal(result.ordered, false);
});

test('an unavailable conversation does not count as an observed empty conversation', async () => {
  const expected = ['m-001'];
  assert.equal(await partialConversationResult(expected, async () => { throw new Error('page crashed'); }), null);
  assert.deepEqual(await partialConversationResult(expected, async () => []), conversationResult(expected, []));
});

test('relay comparison counts shared events once and fails closed on unavailable relays', () => {
  const before = { R1: { available: true, events: [{ id: 'old', kind: 1 }] }, R2: { available: true, events: [] } };
  const after = { R1: { available: true, events: [{ id: 'old', kind: 1 }, { id: 'new', kind: 1 }] }, R2: { available: true, events: [{ id: 'new', kind: 1 }] } };
  assert.deepEqual(compareRelayEvents(before, after, ['new']), { available: true, addedUnique: 1, perRelay: { R1: 1, R2: 1 }, missingPublished: [] });
  assert.equal(compareRelayEvents(before, { R1: { available: false, events: null } }, ['new']).available, false);
  assert.equal(compareRelayEvents(before, { R1: after.R1, R3: after.R2 }, ['new']).available, false);
});

test('offer measurement exempts only classified group frames and counts each notice once', () => {
  const commit = { id: 'commit', kind: 445, group: 'ab', createdAtS: 100 };
  const hello = { id: 'hello', kind: 445, group: 'ab', createdAtS: 101 };
  const offer = { id: 'offer', kind: 445, group: 'ac', createdAtS: 102 };
  const withdraw = { id: 'withdraw', kind: 445, group: 'ac', createdAtS: 103 };
  const before = { R1: { available: true, events: [offer] }, R2: { available: true, events: [] } };
  const after = {
    R1: { available: true, events: [commit, hello, offer] },
    R2: { available: true, events: [commit, hello] },
  };
  const trace = [
    { ...commit, type: 'commit' }, { ...hello, type: 'hello' }, { ...offer, type: 'offer' },
    { ...withdraw, type: 'withdraw' },
  ];
  const proof = measureOfferFrames(before, after, [commit, commit, hello, offer, withdraw], trace);
  assert.equal(proof.available, true);
  assert.deepEqual(proof.unclassified, []);
  assert.deepEqual(proof.notices, ['offer', 'withdraw']);
  assert.deepEqual(proof.events.find(event => event.id === 'commit').storedOn, ['R1', 'R2']);
  assert.deepEqual(proof.events.find(event => event.id === 'withdraw').storedOn, []);
  const onlyControl = measureOfferFrames(before, after, [commit, commit, hello], trace);
  assert.deepEqual(onlyControl.notices, []);
  assert.deepEqual(onlyControl.unclassified, []);
});

test('offer measurement rejects missing, contradictory and unobserved evidence', () => {
  const frame = id => ({ id, kind: 445, group: 'ab', createdAtS: 100 });
  const before = { R1: { available: true, events: [] } };
  const after = { R1: { available: true, events: [frame('relay-only'), frame('wrong-group')] } };
  const result = measureOfferFrames(
    before, after, [frame('no-label'), frame('conflict'), frame('wrong-group')],
    [
      { ...frame('conflict'), type: 'commit' }, { ...frame('conflict'), type: 'offer' },
      { ...frame('wrong-group'), group: 'ac', type: 'hello' },
    ],
  );
  assert.deepEqual(result.unclassified.sort(), ['conflict', 'no-label', 'relay-only', 'wrong-group']);
  assert.equal(measureOfferFrames(before, { R1: { available: false, events: null } }, [], []).available, false);
});

test('an offer stored on a relay counts without a recorded publication attempt', () => {
  const offer = { id: 'relay-only', kind: 445, group: 'ab', createdAtS: 100 };
  const before = { R1: { available: true, events: [] } };
  const after = { R1: { available: true, events: [offer] } };
  const result = measureOfferFrames(before, after, [], [{ ...offer, type: 'offer' }]);
  assert.deepEqual(result.notices, [offer.id]);
  assert.deepEqual(result.unclassified, []);
  assert.equal(result.events[0].attempts, 0);
  assert.deepEqual(result.events[0].storedOn, ['R1']);
});

test('replicas with different creation times cannot classify a group event', () => {
  const commit = { id: 'commit', kind: 445, group: 'ab', createdAtS: 100 };
  const before = { R1: { available: true, events: [] }, R2: { available: true, events: [] } };
  const after = {
    R1: { available: true, events: [commit] },
    R2: { available: true, events: [{ ...commit, createdAtS: 101 }] },
  };
  const result = measureOfferFrames(before, after, [commit], [{ ...commit, type: 'commit' }]);
  assert.deepEqual(result.unclassified, [commit.id]);
  assert.equal(result.events[0].type, null);
});

test('an unknown group frame label cannot classify an event', () => {
  const frame = { id: 'unknown', kind: 445, group: 'ab', createdAtS: 100 };
  const snapshot = { R1: { available: true, events: [] } };
  const result = measureOfferFrames(snapshot, snapshot, [frame], [{ ...frame, type: 'receipt' }]);
  assert.deepEqual(result.unclassified, [frame.id]);
  assert.equal(result.events[0].type, null);
});

test('republication of an old control event remains in the measurement without a notice', () => {
  const hello = { id: 'old-hello', kind: 445, group: 'ab', createdAtS: 100 };
  const snapshot = { R1: { available: true, events: [hello] } };
  const result = measureOfferFrames(snapshot, snapshot, [hello], [{ ...hello, type: 'hello' }]);
  assert.deepEqual(result.notices, []);
  assert.deepEqual(result.unclassified, []);
  assert.deepEqual(result.events.map(event => [event.id, event.attempts, event.storedOn]), [[hello.id, 1, ['R1']]]);
});

test('a relay missing only before the window makes the proof unavailable', () => {
  const before = { R1: { available: true, events: [] } };
  const after = { ...before, R2: { available: true, events: [] } };
  assert.equal(measureOfferFrames(before, after, [], []).available, false);
});

test('frame faults reverse real EVENT delivery and duplicate EVENT without duplicating EOSE or OK', () => {
  const frames = new EventFrames();
  const sent = [];
  const deliver = value => sent.push(JSON.parse(value));
  const first = JSON.stringify(['EVENT', 'sub', { id: 'first', kind: 1 }]);
  const second = JSON.stringify(['EVENT', 'sub', { id: 'second', kind: 1 }]);
  frames.mode = 'hold';
  frames.receive(first, deliver);
  frames.receive(second, deliver);
  frames.receive('["EOSE","sub"]', deliver);
  assert.deepEqual(sent, []);
  frames.release(true);
  assert.deepEqual(sent.map(value => value[2]?.id ?? value[0]), ['second', 'first', 'EOSE']);
  frames.mode = 'duplicate';
  frames.receive(first, deliver);
  frames.receive('["OK","first",true,""]', deliver);
  assert.deepEqual(sent.slice(3).map(value => value[0]), ['EVENT', 'EVENT', 'OK']);
});

test('count unique chat deliveries separately from all published kind 445 events', () => {
  const frame = id => ({ id, kind: 445, group: 'group', createdAtS: 100 });
  const trace = (id, appId, type = 'chat') => ({ ...frame(id), appId, type, room: 'room' });
  const outgoing = [frame('one'), frame('one'), frame('two'), frame('receipt'), frame('unlabelled')];
  const labels = [trace('one', 'a'), trace('one', 'a'), trace('two', 'b'), trace('receipt', 'c', 'reads')];
  const before = { relay: { available: true, events: [] } };
  const after = { relay: { available: true, events: outgoing.slice(1) } };
  const measure = (sent, frames, relays = after) => measureChatFrames(before, relays, sent, frames);
  const result = measure(outgoing, labels);
  assert.deepEqual(result.chatIds, ['one', 'two']);
  assert.equal(result.uniqueMessages, 2);
  assert.deepEqual(result.otherIds, ['receipt']);
  assert.deepEqual(result.unlabelledIds, ['unlabelled']);
  assert.deepEqual(result.invalidIds, []);
  assert.deepEqual(result.comparison.missingPublished, []);
  assert.deepEqual(measure(outgoing, labels.slice(0, 2)).chatIds, ['one']);
  assert.equal(measure(outgoing, [trace('one', 'a'), trace('two', 'a')]).uniqueMessages, 1);
  assert.deepEqual(measure(outgoing, [...labels, trace('one', 'wrong')]).invalidIds, ['one']);
  assert.deepEqual(measure(outgoing, [trace('two', null)]).invalidIds, ['two']);
  assert.deepEqual(measure(outgoing, [...labels, trace('phantom', 'z')]).invalidIds, ['phantom']);
  assert.deepEqual(measure(outgoing, labels, { relay: { available: true, events: outgoing.slice(0, -1) } })
    .comparison.missingPublished, ['unlabelled']);
});
