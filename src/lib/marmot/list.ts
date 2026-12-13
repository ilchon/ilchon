/**
 * My contact list on the relays: fetching copies and publishing the sealed event.
 * The list key and the NIP-44 sealing live in core_js/src/list_crypto.ts.
 *
 * - Queries and publishes never answer NIP-42 auth.
 * - The engine deals in plaintext strings only; shaping and checking the plaintext is
 *   src/engine/contact-list.ts.
 */
import type { NostrEvent } from 'applesauce-core/helpers/event'
import { PrivateKeySigner } from 'applesauce-signers'
import { listFilter, openList } from '../../../core_js/src/list_crypto'
import type { ListCopy, ListFetch } from '../../contracts'
import { secretKeyBytes } from './keys'
import { RelayNetwork, type PublishResults } from './network'

/**
 * Asks `relays` for my list and waits for every one of them (the requestEach rules).
 * Per answering relay, the newest copy that opens. Rejects when no relay answered.
 */
export async function fetchCopies(network: RelayNetwork, relays: string[], secretKeyHex: string): Promise<ListFetch> {
  const each = await network.requestEach(relays, listFilter(secretKeyHex), { waitFor: relays })
  const copies: ListCopy[] = []
  for (const relay of each.answered) {
    const events = [...(each.byRelay[relay] ?? [])].sort((a, b) => b.created_at - a.created_at)
    for (const event of events) {
      const payload = await openList(secretKeyHex, event)
      if (payload === null) continue
      copies.push({ relay, payload, createdAt: event.created_at })
      break
    }
  }
  return { copies, answered: each.answered, asked: each.asked }
}

/** Publishes a sealed list event to `relays` and waits for each one's verdict. No auth. */
export function publishListEvent(network: RelayNetwork, relays: string[], event: NostrEvent): Promise<PublishResults> {
  if (!relays.length) return Promise.resolve({})
  return network.publishAll(relays, event)
}

/**
 * Restore only, on a network of its own that is closed
 * afterwards: my list on `relays`, every one awaited. The list is kept only on the
 * list relays only, so no kind 10002 lookup widens the query (a kind 10002 lookup would
 * only find my chat relays, which never hold it). Rejects when no relay answered.
 */
export async function findList(opts: { secretKeyHex: string; relays: string[] }): Promise<ListFetch> {
  const { secretKeyHex, relays } = opts
  if (!relays.length) throw new Error('no relay answered the request')
  // The signer only exists to satisfy the network; nothing here answers auth.
  const network = new RelayNetwork(relays, new PrivateKeySigner(secretKeyBytes(secretKeyHex)))
  try {
    return await fetchCopies(network, relays, secretKeyHex)
  } finally {
    network.close()
  }
}
