# 5. Following what the person taps

Date: 2026-12-26. Status: accepted.

## Context

v0.2 keeps the guidance on a subject that moves, and lets the person choose it. The build plan suggested one object tracker for everything, refreshed by a detection every second.

## Decision

- **One tap is about the light, two taps follow.** At first one tap did both. But everybody taps a friend for the light, and the photo was then about that friend alone, with the others cut off and the ring lit. One tap still picks somebody who is not in the photo yet, or a thing. Two taps pick one friend out of a group, or anything at all.
- **People are followed by detection.** Faces and bodies are found in every frame anyway, and `PeopleFollower` knows who is who. An appearance tracker on top would cost time and drift onto the background when someone turns around.
- **Everything else is followed by its looks** with Vision's `TrackObjectRequest`, because no detector knows a bicycle from a bowl of noodles. When it is unsure it says nothing, and the choice ends after two and a half seconds without a sighting.
- **Someone chosen is waited for** for the same time. If they were alone, they are found again anywhere in the picture by their height. Next to others they are only found close by, because following the wrong person is worse than letting go.
- **Every frame knows its zoom**, so changing the lens moves the memory along with the picture.
- **A tap on nothing in particular** follows that patch, and says nothing about its size. Holding only locks focus and light.
- **Letting go is one button** at the top. Tapping the subject again would clash with focusing on it.
- **Pets count as subjects without a tap.** `RecognizeAnimalsRequest` finds cats and dogs.

## Consequences

- Turning the phone keeps the choice, because the place on the screen stays the same.
- Two people of the same height who cross while both are unseen can be mixed up. Telling faces apart would solve that, and it is not worth storing anything about faces.
