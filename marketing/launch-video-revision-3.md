# Revision 3: rhythmic music, no water, sharper zoom-ins, editing JSON in Overrides

This revision applies on top of `launch-video-revision-2.md`. Where they conflict, **this file wins**.
Work in `marketing/launch-video-previous-20261217/`. That folder holds the v2 source (`src/v2/`,
`scripts/make-audio-v2.mjs`). **Don't touch `marketing/launch-video/`**: that's the user's own, separate
project.

## What the user said about v2

> The water audio can be removed. The track needs to be a bit more paced to match the transitions: no
> humming and no water sound. Also check whether the zoom-ins work well. In the Overrides section, mention
> that we can edit the JSON in the built-in editor, with no need to upload a JSON file.

## 1. Audio: remove the water and make the music rhythmic

- **Remove the water layer completely**, and the bubbles, the noise bed and the ripple sounds with it.
  The film has no water sound anywhere.
- **Remove the humming:** the sustained pad, the drone and the sub notes. No sound should hold longer
  than about 1 s.
- **Keep the 100 BPM grid** (18 frames a beat, 72 a bar), so that every cut stays on the beat, but give
  it a busier, rhythmic feel:
  - **Kick:** a soft, short thump on beats 1 and 3. It's a sine dropping from 120 Hz to 50 Hz in 80 ms,
    rounded rather than hard-hitting.
  - **Snap or clap:** soft, on beats 2 and 4. Use short band-passed noise around 1.5–2.5 kHz, with a
    2 ms attack and a 60–90 ms decay.
  - **Hats:** closed hats on sixteenths during the features and on eighths in the hook. Use high-passed
    noise above 7 kHz with a 25–40 ms decay, and accent the off-beats with a little velocity variation.
  - **Pluck:** a short plucked arpeggio in D major on sixteenths (kalimba or marimba-like, 150–250 ms
    decay), with the chords changing every bar: D, Bm, G, A.
  - **Bass:** short plucked root notes on eighths, decaying within 150 ms.
- **Transition accents.** This is what makes the music match the transitions:
  - **Before each dove mask and each zoom-through:** a soft riser of filtered noise, swept up over the 8–12
    frames before the cut.
  - **On the cut frame:** one soft "hit" (kick, snap and a pluck chord together).
  - **Title cards:** the drums drop out for one beat as each card writes on, and come back in on the
    card's last word. The cards should feel like breaths.
  - Take the transition frames from `timeline.json`, and add the new override shot (section 3).
- **Structure:**
  - The hook (0:00–0:09) has only the pluck, hats and snap, building up.
  - The full beat starts on **"Not anymore."**
  - The Composer dark beat is a half-time feel: kick on 1 only, and a filtered pluck.
  - The end card is a final hit on the logo, then a short tail of pluck echo (at most 1.5 s), then silence.
- **Keep the four UI ticks.** Keep the engineering rules from revision 2: Float64, a window on every sound,
  24-bit, 0 clipped samples.
- **Loudness:** −15 to −16 LUFS integrated, with the true peak below −1.5 dBTP. This makes it play clearly
  on laptop speakers.
- **Check:**
  - Report the LUFS, the true peak and the clipped-sample count.
  - Render a spectrogram and confirm that nothing sustained shows as a horizontal band (no hum).
  - Look at the waveform around three transitions to confirm the riser and the hit land on the cut frame.

## 2. Zoom-ins: what the frame-by-frame check found, and the fixes

I sampled every feature section of v2 at 0.5-second intervals. The camera moves are smooth, but several
close-ups lose their subject. Fix all of these:

1. **Close-ups crop away the label of what's changing**, so the viewer sees a status without knowing
   what it belongs to:
   - **Simulators:** the toggle close-up cuts its label to "…ators automatically", and the row close-ups
     show spinners and checks with the simulator names cut off.
   - **Apple TV:** the close-ups show *Waiting* and *Installed* with "Living Room · tvOS 26" and
     "Office · tvOS 26" off the left edge.
   - **Composer:** the Send close-up shows the URL field looking empty, because the URL is off the left
     edge.

   **Rule:** every close-up keeps the subject and its state in frame together: the row's name plus its
   status, a field's label plus its value, and the button plus its context. For whole rows, use 1.8–2.4×
   centred on the row, not 3–3.5× on its right end. Keep 3–3.5× only for compact things: the toggle with
   its label, the status field, the QR code and the Send button with the URL beside it.
2. **Text cut in half at the frame edges.** Fragments such as "…ping on the TV." and "…eon installs its
   certificate in them." sit along the top edge during close-ups. Frame each shot so that a line of text is
   either fully in or fully out, or fade out the panel header when the camera is tight.
3. **Dead time at the start of shots.** These shots spend 0.5–1 s nearly empty:
   - The floating Traffic card starts with one row (Simulators, iPhone and Apple TV).
   - The TV outline is empty before the icon appears.
   - The phone outline is empty before it shows Install.
   - The Composer's response pane is empty right after Send.

   Pre-fill each card with three rows before the camera arrives, start each animation as the camera
   lands, and cut the empty frames.
4. **Repetition.** The same "Traffic card fills up" shot appears three times. Keep it whole in
   Simulators. Shorten it to one beat in iPhone and Apple TV, or show it only as a fast pull-back. The time
   you save goes to the new override shot.
5. **The establishing full-window shots are too small to read.** Show them at 1.3–1.5× so the window fills
   the frame width, still for no longer than 1 s.

After the fixes, sample every section again at 0.5-second intervals and look at each frame. No frame may
show a status without its label, half a line of text at an edge, or an empty card or device.

## 3. Overrides: editing the JSON in the app

Add one beat after *Slow (3 s)* is selected and before the "1 override on" banner, about 2 s long:

- **Shot:** a close-up at 2.4–2.8× on the **Body** editor in the *Respond with* panel. Frame the "Body"
  label and the "Format JSON" button with the JSON.
- The cursor clicks into the body. The text `"Watch history is unavailable"` is selected and retyped as
  `"Try again in a minute"`, at about 30 characters a second, with the same syntax colours. Then the
  cursor clicks **Format JSON**, and the JSON re-indents in place with a tiny settle.
- Then a caption card (written on, as the other captions are): **"Edit the JSON right in Pigeon. No files to upload."**
- Then the "1 override on" banner, the red **500** row, and the existing caption *"Test the edge cases
  without touching the server."*
- Take the 2 s from section 2.4 (the shortened repeated Traffic shots), so the film stays exactly
  **90.0 s**. Update `timeline.json` and the audio's transition list.

These are the only new words in the film.

## 3b. Use the pigeon transitions sparingly

The user said the pigeon zooming into the screen as a transition is everywhere and a bit overwhelming.

- Use the **dove mask transition only once**, on the reveal after "Not anymore.", where it means the most.
- **End card:** don't use the mask. The dove makes one small flight and lands into the icon, then the
  wordmark writes on.
- **Into the Composer dark beat:** use no mask. Make a hard cut on the downbeat, where the ash
  background and the dark UI arrive together with the hit, or push into the rail's Composer icon (a
  zoom-through) while the colours invert over 6 frames.
- **Dove flights:** at most two small passes in the whole film (one in the hook, one leading into the end
  card), each under 1 s and at 30 % opacity. Remove the others.
- **Everything else** uses zoom-throughs and hard cuts on the beat. The audio's riser and hit go on those
  transitions instead.

## 4. Output and report

- Render to `out/pigeon-launch-v3.mp4` and stills to `out/stills-v3/`, in `launch-video-previous-20261217/`.
  Keep v1 and v2. **Don't copy anything into `marketing/launch-video/`.**
- 1920×1080, 30 fps, 2700 frames, H.264 at CRF 18, AAC at 48 kHz stereo.
- **Report:**
  - the path, the ffprobe facts, the LUFS, the true peak and the clipped samples
  - what you changed for each zoom finding
  - the frame numbers of the new override shot
  - anything you couldn't do
