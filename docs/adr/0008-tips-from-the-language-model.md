# 8. Tips from the language model on the phone

Date: 2026-12-26. Status: accepted.

## Context

v0.5 adds a button that gives one tip about light or background. iOS 27 has a language model that looks at pictures and works without the internet. Language models make things up, and a wrong tip is worse than none.

## Decision

- **The model chooses, the app speaks.** It picks one of nine tips from a list. The words are written in the app, so a tip is always short, kind and about one thing.
- **What can be measured is measured.** The model gets the brightness of the face and of the rest in numbers, and a tip that the numbers rule out is dropped. No tip is shown then, never a made-up "looks good".
- **A dark face alone proves nothing.** In front of snow, dark skin in the best light measures the same as fair skin in the shade. So numbers never decide that a face is badly lit.
- **It looks before it chooses.** The model first fills in the light and the background in a few words, which makes the choice better.
- **Only when asked, and only once.** It never runs while the picture moves. After ten seconds it gives up.
- **Only the model on the phone.** Apple also offers a larger one on its servers. Reframe does not use it, because no picture leaves the phone.
- **Without the model the button is not there.**

## Consequences

- How good the tips are can only be judged on a real iPhone, with real scenes.
- New tips need new words in the app.
