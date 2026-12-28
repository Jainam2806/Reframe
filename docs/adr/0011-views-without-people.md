# 11. Views without people

Date: 2026-12-27. Status: accepted.

## Context

About half of all travel photos show a place and nobody in it. Reframe said "Point at a person or a view", and then nothing happened at a view: no advice, no light. Only a horizon in the very middle got a word.

## Decision

- **The light comes on for views too**, once something was judged: the phone is level, and either the horizon or the line of the mountains is where it can stay. A street or a forest gives nothing to judge, so the ring stays dark there instead of praising everything.
- **One wish at most.** A peak that is cut off: aim up. Mostly plain sky: aim lower, but never so low that the peak is cut. The horizon in the middle with clearly more to see on one side: more or less sky. After eight seconds, whoever did not follow has decided. The light comes on and the wish is not repeated while the view is the same.
- **The horizon has to be where the phone's tilt says.** That leaves out most tables, walls and roofs. Lakes that mirror the view stay in the middle. When the classifier says that this is a room, no horizon counts.
- **Mountains are found by their sky.** `Skyline` goes down each column of a small grey picture until a plain sky ends, and leaves out masts. Clouds have edges of their own, so under them there is no skyline. That is right as well: a dramatic sky earns its place.
- **A ceiling above a shelf looks the same**, so Apple's image classifier (`ClassifyImageRequest`) has to agree every two seconds that this is outdoors. It is part of iOS and works on the phone alone.
- **Less sky only when it is blue.** Snow under a white sky is as bright as the sky, so only the rocks far below its summit are found, and aiming lower would cut the summit off. Brightness cannot tell the two apart, and colour can: in 64 travel photos clear skies were clearly bluer than white ones.
- **Between two looks the tilt moves the line.** Far things move with the phone and nothing else, so the ring closes smoothly although the picture is only read twice a second.
- **At sunset the sky is the photo**, however plain it is. When the land is dark against it, or the sky glows above the line, nobody hears "Less sky".
- **Walls and slopes at the sides frame a view.** Only a peak in between can be cut off.
- **Nobody is asked to zoom in on the sun.** With a horizon in the picture, a thing that stands out gets a place and no advice about its size.

Exact thirds are only weakly supported by research, so no view is ever sent there.

## Consequences

- The classifier does not run in the simulator, so mountains can only be tried on a phone. The rules are tested with drawn ridges and a visitor who does what the ring says.
- The names of the classes are checked by a test, because a misspelt one would never be found.
- Haze can hide a far range. Then nothing is said, and under a white sky nobody is asked to show less of it.
