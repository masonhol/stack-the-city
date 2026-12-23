# Stack the City

Tap-to-stack tower game prototype. Play it at https://masonhol.github.io/stack-the-city/

## Preview

`next/` holds City Stacker, the renamed redesign where you stack towers inside the city itself. It is published at https://masonhol.github.io/stack-the-city/next/.

- It has its own save (`stc.next.v1`). On first open it copies the live game's save (`stc.v1`) and never writes to it.
- Its service worker (`next/sw.js`) only covers `/next/`, so it can't affect the live game. Raise the number in `CACHE` when an icon or font file changes.
- Only the visible name changed. Keep the `stc.*` save keys and the `stack-city-` daily seed, or saves and dailies break.

## iPhone app

`ios/` wraps `next/` as an iPhone app: see [ios/README.md](ios/README.md). `city-stacker/` holds the help and privacy pages the App Store listing links to.
