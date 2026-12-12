/** Bundle entry: puts the one Promise the web app waits for on globalThis. */
import { ready } from './facade'

;(globalThis as { ilchonCoreReady?: unknown }).ilchonCoreReady = ready()
