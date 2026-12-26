# 4. Framing by rules, level by gravity

Date: 2026-12-26. Status: accepted.

## Context

v0.1 needs advice that is calm, explainable and testable without a phone. The build plan suggested porting ideas from smartcrop.js and finding the horizon in the picture.

## Decision

- **Subjects come from Apple's Vision models:** faces and bodies first, and objectness saliency only when nobody is in view. smartcrop's own skin and edge detection would repeat that work less well, so none of it is ported.
- **Rules place the subject.** Each option puts it on a third or in the middle and is scored for fit, head and foot room and the length of the move.
- **Aim first, then walk.** Errors are measured at the middle of the suggested frame, because walking straight ahead keeps that point still. Measured at the subject, every step closer undid the aim before it. 300 simulated starts now all end lined up within eight changes of advice.
- **The level comes from gravity.** It works in fog, indoors and at night, where there is no horizon to find. Finding the horizon in the picture can be added later for boats and slopes.
- **A small person in a wide view is on purpose.** A whole person under 42% of the height is not asked to walk closer, because the view is the subject and the person gives it scale.
- **Groups belong together.** Everyone near the same size is one subject. On the front camera a friend behind may look much smaller and still belongs.
- **A forgotten face is not a missing person.** Detection drops people for a frame or two, so everyone is remembered for a moment. "Now" only comes from a fresh sighting, with a level phone.
- **The front camera talks about the phone, not the view.** "Phone left" means the same thing in a mirror picture as outside it. "Left" does not.
- **Every threshold is in a `Tuning` struct**, so numbers can change after trying them on a phone.

## Consequences

- All guidance logic runs in milliseconds on Linux and Windows.
- The rules do not know which way someone is looking, so they cannot leave room in front of a face yet. That needs real photos.
