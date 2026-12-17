export function conversationResult(expected, actual) {
  const counts = new Map();
  for (const line of actual) counts.set(line, (counts.get(line) ?? 0) + 1);
  return {
    lines: actual.length,
    lost: expected.filter(line => !counts.has(line)),
    duplicates: [...counts].filter(([, count]) => count > 1).map(([line]) => line),
    unexpected: [...counts.keys()].filter(line => !expected.includes(line)),
    ordered: expected.length === actual.length && expected.every((line, index) => line === actual[index]),
  };
}

export async function partialConversationResult(expected, capture) {
  let actual;
  try {
    actual = await capture();
  } catch {
    return null;
  }
  return conversationResult(expected, actual);
}

export function compareRelayEvents(before, after, published) {
  const available = Object.keys(before).length === Object.keys(after).length &&
    Object.keys(before).every(name => Object.hasOwn(after, name)) &&
    [...Object.values(before), ...Object.values(after)].every(relay => relay.available && Array.isArray(relay.events));
  if (!available) return { available: false, addedUnique: null, perRelay: null, missingPublished: null };
  const oldIds = new Set(Object.values(before).flatMap(relay => relay.events.map(event => event.id)));
  const ids = new Set(Object.values(after).flatMap(relay => relay.events.map(event => event.id)));
  const perRelay = Object.fromEntries(Object.entries(after).map(([name, relay]) => {
    const previous = new Set(before[name].events.map(event => event.id));
    return [name, relay.events.filter(event => !previous.has(event.id)).length];
  }));
  return { available: true, addedUnique: [...ids].filter(id => !oldIds.has(id)).length, perRelay, missingPublished: [...new Set(published)].filter(id => !ids.has(id)) };
}

const groupFrameTypes = new Set(['offer', 'withdraw', 'hello', 'reads', 'chat', 'done', 'push', 'commit', 'proposal']);

export function measureOfferFrames(before, after, published, trace) {
  const available = compareRelayEvents(before, after, []).available;
  if (!available) return { available, events: [], notices: [], unclassified: [] };
  const oldIds = new Set(Object.values(before).flatMap(relay => relay.events.map(event => event.id)));
  const stored = Object.entries(after).flatMap(([name, relay]) =>
    relay.events.filter(event => event.kind === 445).map(event => ({ ...event, relay: name })));
  const outgoing = published.filter(event => event.kind === 445);
  const ids = new Set([
    ...outgoing.map(event => event.id),
    ...stored.filter(event => !oldIds.has(event.id)).map(event => event.id),
  ]);
  const notices = [];
  const unclassified = [];
  const events = [];
  for (const id of ids) {
    const attempts = outgoing.filter(event => event.id === id);
    const copies = stored.filter(event => event.id === id);
    const labels = trace.filter(event => event.id === id);
    const first = attempts[0] ?? copies[0];
    const type = labels[0]?.type;
    const verified = first.group && Number.isInteger(first.createdAtS) && groupFrameTypes.has(type) &&
      [...attempts, ...copies, ...labels].every(event => event.group === first.group && event.createdAtS === first.createdAtS) &&
      labels.every(event => event.type === type && event.room === labels[0].room && event.appId === labels[0].appId);
    if (!verified) unclassified.push(id);
    if (labels.some(event => event.type === 'offer' || event.type === 'withdraw')) notices.push(id);
    events.push({
      id, group: first.group, createdAtS: first.createdAtS, type: verified ? type : null,
      attempts: attempts.length, storedOn: copies.map(event => event.relay), trace: labels,
    });
  }
  return { available, events, notices, unclassified };
}

// Kind 445 is a group envelope. Use the existing app trace for chat identity,
// and keep every outgoing envelope in the independent relay-delivery check.
export function measureChatFrames(before, after, outgoing, trace) {
  const publishedGroupIds = [...new Set(outgoing.filter(event => event.kind === 445).map(event => event.id))];
  const comparison = compareRelayEvents(before, after, publishedGroupIds);
  const { events } = measureOfferFrames(before, after, outgoing, trace);
  const chatIds = [];
  const messages = new Set();
  const otherIds = [];
  const unlabelledIds = [];
  const invalidIds = new Set();
  const old = new Set(Object.values(before).flatMap(relay => (relay.events ?? []).map(event => event.id)));
  for (const event of events) {
    if (event.attempts === 0) continue;
    if (!event.trace.length) unlabelledIds.push(event.id);
    else if (!event.type) invalidIds.add(event.id);
    else if (event.type !== 'chat') otherIds.push(event.id);
    else {
      const { appId } = event.trace[0];
      if (!appId || old.has(event.id)) invalidIds.add(event.id);
      chatIds.push(event.id);
      messages.add(appId);
    }
  }
  for (const frame of trace) {
    if (frame.type === 'chat' && !chatIds.includes(frame.id)) invalidIds.add(frame.id);
  }
  return { publishedGroupIds, comparison, chatIds, uniqueMessages: messages.size, otherIds, unlabelledIds, invalidIds: [...invalidIds] };
}
