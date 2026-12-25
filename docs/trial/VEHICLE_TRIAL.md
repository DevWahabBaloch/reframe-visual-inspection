# Vehicle trial

The comparison has only been tested on drawn images. This trial measures, on real vehicles:

1. Can you get back to the baseline view?
2. Which changes does the app find, and which does it miss?
3. How often does it suggest a change that is not there?

Record results in [photos.csv](photos.csv) (one row per inspection photo) and
[marks.csv](marks.csv) (one row per test mark per inspection).

## Before you start

- iPhone with the app installed. Note the phone model, iOS version and app commit.
- 3 vehicles you have permission to photograph and put stickers on. Include one white or
  silver and one black or dark: reflections and contrast differ most between them.
- Removable stickers or low-tack tape in a colour close to the paint and a contrasting one.
  Test on a hidden spot first. Do not use anything that could mark the paint.
- A ruler or tape measure.

This repository is public. Call the vehicles V1, V2 and V3. Do not commit photos, reports,
number plates or names.

## The views

The app drops any region under 0.08 % of the compared area. In a portrait photo that is a square
about **3 % of the frame's width** on each side. These figures are calculated from the threshold in
the code, not measured:

| Width of the scene in the frame | Smallest region reported, about |
| --- | --- |
| 1.5 m (one door) | 5 x 5 cm |
| 2.5 m (front or rear of a car) | 8 x 8 cm |
| 5 m (a whole side) | 16 x 16 cm |

So a whole-side photo cannot find small damage. The trial uses five views to show the
difference. Add the asset with only these, deleting the other suggested views:

| View | Frame |
| --- | --- |
| Front | the whole front |
| Rear | the whole rear |
| Left side | the whole left side |
| Left door | the front left door only, about 1.5 m across |
| Right door | the front right door only, about 1.5 m across |

Keep the phone upright (portrait) at 1x zoom, and write down the width of the scene and your
distance. Remember your standing spot but do not mark it: finding it again is part of the test.

## The runs

| Run | When | Test marks | What it measures |
| --- | --- | --- | --- |
| 0 Baseline | Day 1 | none | creates the reference |
| 1 Control | 10 minutes after the baseline | none | false suggestions at their lowest |
| 2 Changes | 3 hours or more later | 8 per vehicle | found and missed changes |
| 3 Conditions | another day, marks removed: different light, or wet or dirty | none | false suggestions in normal use |

3 vehicles x 5 views x 3 inspections = 45 inspection photos and 24 test marks.

### Test marks for run 2

Flat paint for most, with some near a reflection or an edge. "Close" means close to the paint
colour. A line stands in for a scratch.

| View | Mark A | Mark B |
| --- | --- | --- |
| Front | 5 x 5 cm, contrasting | 20 x 20 cm, close |
| Rear | 5 x 5 cm, close | 20 x 20 cm, contrasting |
| Left door | 10 x 10 cm, contrasting | line 15 cm x 3 mm, close |
| Right door | 10 x 10 cm, close | line 15 cm x 3 mm, contrasting |

The left door marks also appear in the Left side photo. Record them for both views. Expect the
5 cm marks on front and rear, the lines, and the door marks in the whole-side photo to be
missed. The trial shows where the real limit is.

## Each photo

1. Start a **Routine check** and open the view.
2. Follow the on-screen guidance. Time how long it takes to show **Aligned**.
3. Capture. If it is not aligned after 60 seconds, capture anyway and record that.
4. **Keep the first photo.** Do not retake to get a better result. If you must, record both.
5. Before deciding anything, count the suggested areas. For each one: **Confirm** if it is a
   test mark or a real change, **Dismiss** if not, and write what caused it (reflection,
   shadow, dirt, water, background, person, misalignment, other).
6. Drag **Compare** once and note if the two photos are visibly offset.
7. Add any missed mark by hand with **Add mark**, after recording it as missed.

After each inspection, sign it and share the PDF to somewhere off the phone. Deleting the app
deletes everything.

Also once per vehicle: during run 3, photograph one view from a clearly wrong position. The
app should say the photo does not match. Record it in the notes.

## Also note

Anything that slowed you down or confused you, hard-to-read screens in sunlight, haptics you
did not feel, crashes, battery drain and heat.

## Proposed targets

These are starting proposals, not a standard. Decide your own **before** the trial.

| Measure | Proposed target | Result |
| --- | --- | --- |
| Views aligned within 60 s | 9 of 10 | |
| Marks of 10 cm or more found, either colour (not the whole-side photo) | 10 of 12 | |
| False suggestions per photo, run 1 | 0.5 or fewer | |
| False suggestions per photo, run 3 | 2 or fewer | |
| Wrong-position photos refused | 3 of 3 | |
| Crashes or lost records | 0 | |

## Afterwards

Send back both sheets, plus a few photo pairs where the app was wrong (plates covered), for
tuning. Three vehicles on one phone shows where the problems are. It does not prove an error
rate for other vehicles, phones or weather.
