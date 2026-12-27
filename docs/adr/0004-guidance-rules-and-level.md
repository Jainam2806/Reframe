# 4. Framing by rules, level by gravity

Date: 2026-12-26. Status: accepted.

## Context

v0.1 needs advice that is calm, explainable and testable without a phone. The build plan suggested porting ideas from smartcrop.js and finding the horizon in the picture.

## Decision

- **Subjects come from Apple's Vision models:** faces and bodies first, and objectness saliency in every frame until someone is large enough to be the subject for certain. After that it runs four times a second, to remember the landmark people walk past. smartcrop's own skin and edge detection would repeat that work less well, so none of it is ported.
- **Rules place the subject.** Each option puts it on a third or in the middle and is scored for fit, head and foot room and the length of the move.
- **Aim first, then walk.** Errors are measured at the middle of the suggested frame, because walking straight ahead keeps that point still. Measured at the subject, every step closer undid the aim before it. 300 simulated starts now all end lined up within eight changes of advice. So do 200 with a brisk hand that reacts a quarter of a second late, at 12 frames a second, and nearly all at 5.
- **The level comes from gravity.** It works in fog, indoors and at night, where there is no horizon to find. Finding the horizon in the picture can be added later for boats and slopes.
- **A small person in a wide view is on purpose.** A whole person under 42% of the height is not asked to walk closer, because the view is the subject and the person gives it scale.
- **A picture that is fine is left alone.** When nobody has been told to move yet, an aim within 8.5% of the picture counts as right, as long as nobody is cut off or touches the edge. Once a move has begun it goes on to 3.5%, so that it ends in one go. Research supports exact thirds only weakly ([Amirshahi and others, 2014](https://uniklinikum-jena.de/anatomie1_media/Inhalte/AmirshahiARTP2014-font-1.pdf)).
- **What stands complete above somebody keeps its top.** In front of a temple or a range of mountains people stand low, so that all of it fits. Aiming down to their eyes would cut it off. A small grey picture shows whether something covers three quarters of the width above all heads, with sky left above it. Then aiming down stops at its top.
- **Room above the head is used first.** When feet are missing and there is empty room above, tilting costs nothing and comes before a step back.
- **Groups belong together.** Everyone near the same size is one subject. On the front camera a friend behind may look much smaller and still belongs.
- **Who belongs together is judged by size and place.** Someone about as tall as the tallest is with them. Someone smaller is only with them when their head is lower too, because a child or a person who sits is lower down, and a stranger further back on the same ground has their head about as high as the phone. A face nearly as large as the others' also shows that somebody is as near, such as a child on a wall. A smaller person who is cut off at the side of the picture never joins. A tap overrules all of it. A friend much further back looks the same as a stranger, so they need the tap, and so does somebody without a visible face on a higher step.
- **Closer than about 60 centimetres, faces come out wide.** Reframe works out the distance from the height of the face and the zoom, and suggests to step back and zoom in, once and without holding the light back. Bryan, Perona and Adolphs [showed](https://pmc.ncbi.nlm.nih.gov/articles/PMC3448657) in 2012 that people judge the same face less kindly in a photo from 45 centimetres than from 135. An arm is no longer than that, so selfies are left alone.
- **Feet are looked for, not worked out.** Someone who is in the picture from head to shin gets no "Now" until their body ends above the edge of the picture. The first version guessed where the feet are, from 7.5 face boxes per person. That number was for heads: a head is higher than a face box, and children are shorter in heads, 5.7 at the age of two against 7.5 for a teenager ([Applied Sciences 2024, 14(16), 7185](https://www.mdpi.com/2076-3417/14/16/7185)). A guess now only says how far to step back. A cut above the knee stays a choice and lights up. Whether a cut is above the knee is told from the faces that show and from the shape of the body together, because children and grown-ups differ in the first. A child in a wide coat, cut at the knee, can still pass for a half-length shot, and so can somebody who sits. There is no time limit: whoever cannot step back can zoom out, and the shutter works without the light.
- **A forgotten face is not a missing person.** Detection drops people for a frame or two, so everyone is remembered for a moment. "Now" only lights up on a fresh sighting and stays lit through a blink. A horizon that is slightly off keeps it dark. One that is far off is taken as a choice.
- **People walking by change nothing.** Someone new has to stay for a moment and stand still before the advice includes them, and a friend who is covered is waited for.
- **Every limit has two sides.** Judging the opposite takes more than judging the same again. Without that, someone standing right at a limit got "Step back" and "Up" in turns.
- **The front camera talks about the phone, not the view.** "Phone left" means the same thing in a mirror picture as outside it. "Left" does not.
- **The numbers that a phone will correct are in `Tuning` structs**, all reachable from `GuidanceEngine.Tuning` and `LevelTracker.Tuning`, so they can change after trying them on a phone.

## Consequences

- 64 private photos of people, trips, animals and food were marked by hand and compared with the word of a reviewer who judged them without knowing the rules. The first rules left 8 of the 28 pictures alone that the reviewer called fine, and gave the same advice for 14 of the 36 others. With the changes above it is 19 and 18. The boxes were not made by Vision, and the rules were changed on the same photos, so new photos have to confirm it.
- The rules still miss: friends who are small in an empty place, something large that touches one side, a person behind somebody who is out of focus, and things that should be moved out of the picture.
- All guidance logic runs in milliseconds on Linux and Windows.
- How high Vision draws a face box next to a real head is not published. Photos of whole people have to show it.
- The rules do not know which way someone is looking, so they cannot leave room in front of a face yet. That needs real photos.
