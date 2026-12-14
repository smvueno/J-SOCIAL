# Experiment: Instagram Direct idle (`experiment/ig-lite`)

## Goal

Lower CPU while Direct inbox/chat is **open and idle**. Reels must stay startable. Same screen after tab switch.

## Split

| Layer | Role |
|---|---|
| Main WebKit freeze/thaw | Soft background pause (soft rAF + JS media pause). **No** `setAllMediaPlaybackSuspended` on leave (wedged IG Reels). |
| `Recipes/instagram/optimize.js` | Direct CSS lite only. Off when `/p/`/`/reel` **or** a large in-page `<video>` (in-chat Reel overlay). No rAF wrapping. |

## Reliability notes

rAF caps + WK media-suspend + thaw `video.play()` caused intermittent unplayable Reels. Removed.

## Verify

`./scripts/check.sh` then `./scripts/run.sh`. Idle Direct → lower CPU; open Reel → tap play works after tab switches.
