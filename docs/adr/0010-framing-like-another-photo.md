# 10. Framing like another photo

Date: 2026-12-26. Status: accepted.

## Context

People often have a photo in mind. Rules for good framing cannot guess it, and a trained model would need photos that nobody gave for that.

## Decision

- **The person picks the photo** in Apple's picker, which runs outside the app. Reframe sees that one photo, needs no permission for the library, and forgets it when the person stops, closes the app or leaves it for a quarter of an hour.
- **Only numbers decide:** where the eyes or the middle of a thing are, how large the face, the person or the thing is, and which way up the photo is. The same tracker that chooses the subject in the live picture chooses it in the photo.
- **The rules about good framing wait meanwhile.** Whoever copies a photo that is cut at the knees wants that cut. "Now" means that the place and the size are the same, and not that they are good. Two things hold all the same: when nobody was cut off at a side of the photo, nobody is now, even if there are more of them, and whoever was in it from head to toe keeps their feet.
- **Whole people are compared by their height, others by their faces, and without a face by their shoulders.** A child then gets as large a place as the grown-up in the photo. When somebody turns away, their face is remembered from their body.
- **Another shape sits inside the picture.** A square photo is matched in the middle of the taller picture, so that a square cut from it is the same.
- **When there is no clear subject, Reframe says so** and changes nothing.
- **"Same photo with me" uses the photo that was just taken.** Whoever gets the phone is guided to its framing, until the owner opens the photos again. A saved frame without anybody in it would not say how large a person should be, so a photo of an empty place is turned down.

## Consequences

- It copies place and size. Pose, light and perspective are the person's own work, which is why the photo stays on the screen, small, and grows with a tap.
- A telephoto portrait and a wide one can match in size and still look different, because of the distance.
- No open-source code that fits was found, so this is Apple's frameworks and our own rules.
