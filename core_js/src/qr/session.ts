/**
 * One camera session of qr-scanner on a given <video>. It reports each distinct text once
 * and nothing after stop(). Shared with the React scanner's rules: back camera, 8 scans a
 * second, no overlay drawing.
 */
import Scanner from 'qr-scanner'

export interface QrSession {
  start(): Promise<void>
  stop(): void
}

export function newQrSession(video: HTMLVideoElement, onText: (text: string) => void): QrSession {
  let stopped = false
  const seen = new Set<string>()
  if (!navigator.mediaDevices?.getUserMedia) {
    return {
      start: () => Promise.reject(new Error('no getUserMedia')),
      stop() {
        stopped = true
      },
    }
  }
  const scanner = new Scanner(
    video,
    (result) => {
      const text = result.data
      if (stopped || !text || seen.has(text)) return
      seen.add(text)
      onText(text)
    },
    {
      preferredCamera: 'environment',
      returnDetailedScanResult: true,
      maxScansPerSecond: 8,
      highlightScanRegion: false,
      highlightCodeOutline: false,
      onDecodeError: () => {},
    },
  )
  return {
    start: () => scanner.start(),
    stop() {
      stopped = true
      scanner.stop()
      scanner.destroy()
    },
  }
}
