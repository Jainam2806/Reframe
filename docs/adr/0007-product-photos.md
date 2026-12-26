# 7. Product photos

Date: 2026-12-26. Status: accepted.

## Context

v0.4 is for photos of things to sell. A feed looks good when every product has the same shape, room and look, and a plain background. The plan asks for margins, a warning for busy backgrounds, and an album for each batch.

## Decision

- **A mode of its own.** Products and people need opposite rules: a product fills its frame and sits in the middle, and a hand that holds it is not the subject. Switching starts the guidance over.
- **The exact room comes from the cut, not from the person.** Nobody can hold a phone so that every margin is 12%. The guidance gets them close, and the photo is then cut around the product to exactly the chosen room. If that would leave too little of the photo, it gets the usual cut.
- **Vision cuts the product out.** Its box is much tighter than the one for what stands out, and everything outside of it is the background. This runs five times a second, because products stand still.
- **A background is busy when it has many edges.** Light that fades and soft shadows have none. The limits were set with sample photos: a wooden table is fine, gravel, brick and a full garage are not.
- **The shop has its own look**, so switching back and forth never mixes up a feed.
- **The album is a choice.** iOS lets an app add photos without seeing any, and Reframe works that way. An album needs access to the whole library, so Reframe only asks when someone switches the album on. Without that access, photos go to the library as usual.

## Consequences

- The warning says what to do and never stops the shutter.
- What counts as busy was measured on eight photos and needs real shop photos to get right.
- The original is still kept, so a cut can be undone in Photos.
