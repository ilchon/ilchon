export interface StorageSnapshot {
  keyCount: number
  contactCount: number
  contactPublicKeysSha256: string
}

/** Produces only counts and a digest, without returning contact public keys or record values. */
export async function storageFingerprint(keyCount: number, contactPublicKeys: readonly string[]): Promise<StorageSnapshot> {
  if (!Number.isSafeInteger(keyCount) || keyCount < 0) throw new Error('invalid-key-count')
  if (contactPublicKeys.some((key) => !/^[0-9a-f]{64}$/.test(key))) throw new Error('invalid-contact-public-key')
  const bytes = new TextEncoder().encode([...contactPublicKeys].sort().join('\n'))
  const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))
  return {
    keyCount,
    contactCount: contactPublicKeys.length,
    contactPublicKeysSha256: Array.from(hash, (byte) => byte.toString(16).padStart(2, '0')).join(''),
  }
}

/** Counts all object stores in one readonly transaction. Call while the profile has no pending writes. */
export function indexedDbKeyCount(database: IDBDatabase): Promise<number> {
  const names = Array.from(database.objectStoreNames)
  if (names.length === 0) return Promise.resolve(0)
  return new Promise((resolve, reject) => {
    const transaction = database.transaction(names, 'readonly')
    let count = 0
    transaction.oncomplete = () => resolve(count)
    transaction.onerror = transaction.onabort = () => reject(new Error('storage-unavailable'))
    for (const name of names) {
      const request = transaction.objectStore(name).count()
      request.onsuccess = () => { count += request.result }
    }
  })
}

/** Capture before and after each build opens the same IndexedDB, with the profile unlocked and idle. */
export async function captureIndexedDbStorage(database: IDBDatabase, readContactPublicKeys: () => Promise<readonly string[]>): Promise<StorageSnapshot> {
  const publicKeys = await readContactPublicKeys()
  return storageFingerprint(await indexedDbKeyCount(database), publicKeys)
}

/** Compares two captures; callers persist only these counts and hashes between builds. */
export function compareStorageSnapshots(before: StorageSnapshot, after: StorageSnapshot) {
  const keyCountEqual = before.keyCount === after.keyCount
  const contactsEqual = before.contactCount === after.contactCount && before.contactPublicKeysSha256 === after.contactPublicKeysSha256
  return { preserved: keyCountEqual && contactsEqual, keyCountEqual, contactsEqual }
}
