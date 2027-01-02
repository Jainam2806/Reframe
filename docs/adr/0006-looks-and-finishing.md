# 6. Film looks as numbers, and an original that never changes

Date: 2026-12-26. Status: accepted.

## Context

v0.3 adds film looks, borders, a date stamp and shapes for posting. The plan expected colour tables made by hand in a grading tool, custom shader kernels, and a font for the date.

## Decision

- **A look is a set of numbers in `ReframeCore`.** The colour table is worked out from them in OkLab, so a look can be tested, compared and changed in a pull request. Nobody needs a grading tool, and nothing is copied from a film or another app.
- **Skin comes first.** Colour casts hit dark skin hardest, so skin colours get a quarter of them. A test holds eight skin tones, from dark to light, to a small change in hue and brightness for every look.
- **Core Image's own filters** do glow, corners and grain. Custom kernels need special build steps in a Swift package, and the built-in ones are fast enough for live video.
- **Bright light glows in a thin edge**, as on film. The first version was two to three times as wide, and snow or a white sky behind somebody turned dark hair red. Black has no colour either: the one in the shadows begins above it.
- **Every size is a share of the photo.** That is what makes the small live picture and the large file match. A test on a Mac compares both.
- **The original is saved first and stays.** The finished version is added as an edit, so "Revert" in Photos takes the look off. If Photos refuses that, it gets both as two photos.
- **The date is drawn with seven segments**, like the cameras that burned it into the film. No font has to be shipped.
- **Wide photos are put right.** A wide lens pulls faces near the edge apart. iOS can correct that by what is in the photo, and leaves it off unless an app asks. The saved photo may show slightly more or less than the live picture then.
- **The focus follows whoever was tapped.** People move after a tap, because Reframe asks them to. iOS 27 keeps the tapped subject sharp by itself, as long as [an output listens](https://developer.apple.com/documentation/avfoundation/avcapturedevice/iscontinuousautofocustrackingenabled). Where a camera cannot do that, it focuses once, and looks after itself again one second after the system says that the picture has changed. Either way a tap is over at the latest eight seconds after the last touch, and holding locks for good.
- **A cut goes around the person.** The guidance knows who the photo is about, so 9:16 never cuts them in half when it can be avoided.

## Consequences

- Photos with a look are not taken as quick versions that Photos finishes later, so they take longer to save. They come out at 12 megapixels instead of 24, because the system makes 24 only when Photos finishes the photo. An engineer at Apple [confirmed](https://developer.apple.com/forums/thread/792999) that there is no other way. 48 would be possible, from a single frame, which costs quality in little light and time after each press. For a film look on a phone or in a post, 12 from several frames is the better start.
- A photo without a look is a quick version that Photos finishes. Shared from Reframe right away, it is still that quick version, because Reframe may only add to Photos and cannot fetch the finished one. The device checklist compares the two.
- Going from quick versions to whole photos rebuilds a part of the camera and would lose photos that are still being made. So a photo with a look waits for them, and one without a look comes out whole that once.
- When a look cannot be made twice in a row, the photo is saved without it, and Reframe says so.
- Loopix, an open-source film camera, was looked at and not used: its licence forbids commercial use, and this repo does not want to pass that condition on.
- A finished photo with a look loses the extra brightness of HDR, which suits faded film. A photo saved as it is keeps everything, and so does one that only gets a border, a date or another shape: it is made twice, plain and bright, and Core Image saves the difference next to it.
- The look is written next to the original before anything else happens. If the app is closed before the photo is developed, the next launch does it.
- The graphics chip is off limits in the background, so a photo that is developed after the app was left takes the slower way.
