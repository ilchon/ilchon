# ilchon design kit (src/ui)

Web port of the Coconut Design System. Coconut light is the only theme; the page uses a white background and dark text.
Import everything from `'../ui'` (or `'./ui'`). Importing it also loads `tokens.css` and registers the kit's own strings (i18n namespace `ui`), so no CSS import is needed in `main.tsx`.
Wrap the app once in `<ToastProvider>`. Controls are 44px touch targets; text inputs are 16px (no iOS zoom).

## Where things are

Colors, radii, spacing, font sizes, heights, motion, safe-area and layout values are CSS variables in `tokens.css` (`pnpm check:tokens` keeps CSS on them). Components, their props and the icons are exported from `index.ts`; the types are the reference. Helpers `cx` and `useKeepCaret` are exported there too.

## Behaviour worth knowing
- `TextField` and `Segmented` hand `onChange` the value, not the event.
- `BottomNav` is fixed to the bottom; give the scrolling content the `.ui-has-nav` class.
- `BottomSheet` closes on the back button (all open sheets share one history entry, `sheet-back.ts`) and locks page scroll.
- `Dialog` is controlled: the caller closes it inside `onConfirm` and `onCancel`.

## Notes
- Fonts: `public/fonts` (Pretendard 400/700, SpaceGrotesk 400/500/700), loaded from `/fonts/...`.
- Light is the only theme; there is no theme switch or `prefers-color-scheme` override. Primary buttons and selected chips keep Coconut lime with dark text. `--c-brand` is marmot brown for small brand accents only.
- Motion honors `prefers-reduced-motion` globally.
