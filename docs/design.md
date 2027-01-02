# Design

Reframe's look is called **Ring**, chosen from three drawn versions on 2026-12-26. The shutter is the guide, and the picture stays almost empty.

## The idea

You look at your subject, not at an interface. So guidance has to work from the corner of your eye and through your hand.

1. **The ring around the shutter** lights up on the side to move toward and closes as the framing gets better. Direction and distance are one shape. When the size is wrong it lights up from four sides, so closer never looks like up.
2. **Light at the edge of the picture** glows on the side to move toward, with a solid bar that a sunset cannot swallow. You catch it while looking at the subject, so nobody has to look down at the shutter.
3. **Your hand knows.** Soft ticks come while the framing gets better and grow on the way, and one clear tap with a lit border says "now".
4. **One short word** next to the ring: "Aim left", "Step closer", "Hold still", "Now". One move at a time.
5. **The words are a button.** A tap shows the reason in the same place for three seconds, such as "Feet are cut off". When the zoom can do what they say, a magnifier beside them does it, for people at a railing.
6. **"Now" always means now.** The lit ring and the word come together. What could be better still, such as a pole behind the head, stands in small letters at the edge of the picture.
7. **A thin frame in the picture** shows what the better photo would hold. When it is right, that same frame grows to the edge and lights up.
8. **The moment it lines up is an event.** The marks snap inward and send one ring out, and the word "Now" comes larger and wider than any other. It is the only thing in the guidance that bounces.
9. **The ring is also the timer.** The marks go out one by one until only the top is left. They are in ink then, because the signal colour is about the framing alone.

The first screen plays exactly this with a drawn friend and the real guidance rules, before it asks for the camera. Showing it takes three seconds, and nobody reads instructions.

## Colour

| Name | Value | Use |
| --- | --- | --- |
| Body | `#101214` | Around the picture, so the picture is the brightest thing |
| Ink | `#F7F5F0` | Icons, words, the shutter |
| Quiet ink | `#A9ABB0` | Secondary words |
| Signal | `#FF6A45` | Guidance only: the way to go, and the moment to shoot |
| On signal | `#1B0F0B` | Marks on the signal colour |

Signal never decorates. If it is on the screen, it means something about the framing. Every pair is tested for contrast in `PaletteTests`. Colour never carries a message alone: each state also has a word, a symbol and a tap.

When nothing is found, a quiet line says what to point at, until the first shot has lined up. Turning the guidance off is in Settings, because a stray tap used to silence the app for good. Holding the words brings quiet for a while: "Quiet" stands in their place, a tap on it or a break of ten minutes brings them back.

The picture starts out without a grid. The level leaves once the phone is straight. What a button did shows for a moment where the word is.

Everything drawn over the picture is light with a dark edge, so it can be read over snow and at night.

## Type, icons and motion

- San Francisco in bold for the word, regular text styles elsewhere, so large text works.
- SF Symbols, 48 point targets or larger. Icons turn with the phone and stay in place.
- Things you touch answer in about 0.28 seconds with a spring. Guidance moves slower and never bounces, because it has to feel calm. The one exception is the moment a shot lines up.
- With Increase Contrast or Reduce Transparency on, the grounds behind icons turn solid and lines get thicker. With Reduce Motion on, nothing scales or slides. States still change colour, symbol and word.

## Icon

The ring a moment before "Now": most marks are lit, and the way that is left points to the upper right. It has 18 thick marks in place of the 60 thin ones in the app, because thin lines blur on a Home Screen. `scripts/draw-icon.py` draws it from the colours above. The screen that iOS shows while the app starts has the body colour, so nothing flashes at night.

## Changing the look

Only `RingLook` knows the layout. It uses `GuideModel` and `ShootingModel`, which know nothing about it. Colours are in `Palette`, and the two that iOS needs before the app runs are in `App/Assets.xcassets`. Another look is a new view and a new palette.

## What was studied, and what it changed

Nothing was copied from these. They shaped decisions.

| Source | Licence | What it changed here |
| --- | --- | --- |
| [twostraws/SwiftUI-Agent-Skill](https://github.com/twostraws/SwiftUI-Agent-Skill) | MIT | Shared sizes in one place, real text labels on icon buttons, 44 point minimum targets |
| [AvdLee/SwiftUI-Agent-Skill](https://github.com/AvdLee/SwiftUI-Agent-Skill) | MIT | No Liquid Glass over the picture: glass bends what is behind it, and here that is the photo |
| [CharlesWiltgen/Axiom](https://github.com/CharlesWiltgen/Axiom) | MIT | Deferred start of outputs for a faster first picture, responsive capture, upright photos from the rotation coordinator |
| [AThevon/genjutsu](https://github.com/AThevon/genjutsu) | MIT | Named springs, nothing scales from zero, the shutter within reach of the thumb, no decoration without a meaning |
| [slaycamera/composition-guides](https://github.com/slaycamera/composition-guides) | CC BY 4.0 | Confirmed eyes near the upper third for portraits and small people in scenery as a separate style |
| [ai-smart-framing-camera](https://github.com/emlavankhoahienma-hue/ai-smart-framing-camera) | MIT | Showed that zoom advice belongs beside "come closer" |
| [1€ filter](https://gery.casiez.net/1euro/), Casiez, Roussel and Vogel, 2012 | Paper | How boxes are smoothed without lag |

[ShipSwift](https://github.com/signerlabs/ShipSwift), [Inferno](https://github.com/twostraws/Inferno), [Swift-Concurrency-Agent-Skill](https://github.com/AvdLee/Swift-Concurrency-Agent-Skill) and [claude-code-apple-skills](https://github.com/rshankras/claude-code-apple-skills) were found but not read in depth. The shader collections may help with film looks in v0.3.
