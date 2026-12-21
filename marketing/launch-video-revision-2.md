# Revision 2: faster, closer, and better water

This revision replaces parts of `launch-video-prompt.md`. Where they conflict, **this file wins**. The
following stay as they are: the colours and fonts, the rebuilt UI components, the dove artwork, the
honest claims and section 11 (Don'ts) of the brief.

## What the user said about version 1

> This is too slow, and the sound of the water is like waves and too cracked. Use the transitions and tone
> of Claude's feature-release videos on YouTube, but with our theme. Zoom-ins are also appreciated.

## What those release videos do (watched frame by frame)

These are observations about the *format*. Don't copy any of Anthropic's marks, colours, fonts or footage.

- **The UI is the film.** Most shots are tight close-ups of the product, with the UI filling the frame.
  Text in the UI reads at 28–48 px on screen, not 12 px. The full window is seen only for a moment, as a
  "where are we" beat, and then the camera moves in.
- **The camera keeps moving.** It glides across the UI and follows the cursor and the thing changing: a
  field filling in, a status flipping, a chart line drawing. There are no static holds longer than about
  1.5 s.
- **The shots are short.** Each one lasts 1.5–3 s, and cuts land on the music's beat.
- **Title cards are brief and sparse.** Short serif lines sit on a plain warm, light background, written
  on word by word, and held for only 1–1.5 s. There are no titles laid over the UI while it's being shown.
- **Transitions come from the brand mark.** The logo mark morphs or scales up into a soft shape that
  fills the frame and becomes the next scene (a shape mask reveal). Other transitions are zoom-throughs
  (the camera pushes into one UI element until it fills the frame, revealing the next screen) and hard
  cuts on the beat. No cross-dissolves longer than 6 frames.
- **The background is warm and light**, with a very faint grid-paper texture behind the floating UI.
- **The tone is human and a little playful.** Real-feeling typing, a cursor with intent, small UI moments
  that land on the beat.
- **The end card** shows the mark animating, then the wordmark writing on, then one short availability
  line on a plain card.

## The new direction, in Pigeon's theme

### Look
- **Main background:** ivory `#F2EDE0`, with title cards on `#FAF8F2`. Add a very faint grid-paper texture
  (1 px lines at 40 px spacing, `#2B3340` at 3–4 % opacity).
- **Title text:** deep ash `#2B3340` in Source Serif 4, 72–96 px. Write each line on word by word, about
  4 frames per word, with a 10 px rise and fade.
- **UI:** light mode on ivory, with a soft shadow (0 30 px 80 px, `rgba(43,51,64,0.18)`).
- **Dark beat:** the Composer scene switches the whole film to ash (`#2B3340` background, ivory text, dark
  UI). It flips with the dove mask transition and flips back for the end card.
- **Water texture:** remove the full-screen caustic texture. The water now shows only as the two ripple
  rings (the reveal and the end card), drawn as thin ash rings at 8–10 % on ivory.

### Camera (the main change)
- Build or extend `src/camera.ts` into a keyframed **virtual camera** over the rendered window:
  `{frame, x, y, scale}` keyframes, with eased moves (cubic-bezier `0.65, 0, 0.35, 1`, 14–22 frames) and a
  slow drift (at most 1.5 % per second) between keyframes, so it's never perfectly still.
- Close-ups use a scale of **2.2×–3.5×** on the action: the toggle, a simulator row's check, the QR code,
  the Install Profile button and its status, the status field going 200 → 500, the red 500 row, the cURL
  field and the 200 OK.
- The camera follows the cursor during clicks: it leads slightly, then settles as the click lands.
- Render the window at **2× device scale** (render the components at double size and scale down), so the
  text stays sharp at 3.5×. Check a still at the tightest zoom for blur.
- Optional: `@remotion/motion-blur` with `CameraMotionBlur` (a 0.3 shutter and 6 samples) only on fast
  camera moves, if the render time stays reasonable. Skip it if it isn't.

### Transitions
1. **The dove mask** (the signature move, used three times: reveal, the dark beat, the end card). The
   dove silhouette in deep ash scales up from 120 px until its body fills the frame. Inside the shape, the
   next scene is revealed (a clip-path or SVG mask), over 16–20 frames with an ease-in-out. Use a smooth
   rounded blob grown from the dove's body for the final fill, so the edge stays soft.
2. **Zoom-through** (most feature-to-feature moves). The camera pushes into a UI element, for example a
   Setup sidebar item, until it fills the frame (in 10–14 frames). The next screen is revealed inside it.
3. **Hard cuts on the beat**, between close-ups within a feature.
4. Don't use slow cross-dissolves. Fades between shots last 6 frames at most.

### The dove in flight
Keep it, but make it quicker. There are three or four small passes in all, each 0.8–1.2 s, at 30–45 %
opacity, in ash on light backgrounds and ivory on the dark beat. Each pass lands on a title card or
leads into a dove mask transition.

## Pacing and storyboard (90 s, 2700 frames, music at 100 BPM)

At 100 BPM a beat is 18 frames and a bar is 72 frames. Start and end every shot on a beat, and as
often as possible on a bar.

| Time | Section | Shots |
|---|---|---|
| 0:00–0:02 | Mark | A small dove mark on ivory makes one wing beat, then holds. |
| 0:02–0:09 | Hook | 1. **"Tired of restarting Charles every 30 minutes?"** (written on, 2 s). 2. A tight close-up of a "30:00" timer snapping down to "0:00" in 1 s, with a soft tick. 3. **"Cluttered windows. Dated UI."** (1.5 s), over a quick glimpse of the abstract cluttered window at 15 % with a blur. 4. **"Not anymore."** (1 s). |
| 0:09–0:15 | Reveal | A dove mask transition reveals the Pigeon icon, with the first ripple. **"Meet Pigeon."** writes on under it. Then the icon tile scales up and becomes the app window (a zoom-through). The camera starts at 3× on the traffic rows streaming in and pulls back to the full window. |
| 0:15–0:31 | Simulators | 1. Title card **"Every simulator. Zero setup."** (1.2 s). 2. The full window, Setup › Simulators (1 s). 3. A 3× close-up of the toggle turning on. 4. The camera glides down the three simulator rows as each gets its green check, on the beat. 5. A 2.5× close-up of the Traffic card filling with simulator-tagged calls. 6. **"Boot a simulator. Pigeon does the rest."** as a short caption card (1 s). |
| 0:31–0:47 | iPhone | 1. A zoom-through on the sidebar's "iPhone & Apple TV". 2. Title card **"Your iPhone. One scan."** 3. A 3× close-up on the QR code. 4. The flat phone outline slides in and the scan line passes. 5. The phone screen at 2.5× shows Install, then the check. 6. iPhone-tagged rows arriving, at 2.5×. 7. A caption card: **"Install the profile, trust it once, done."** |
| 0:47–1:03 | Apple TV | 1. Title card **"Apple TV. One click."** 2. The full window, Apple TV install (0.8 s). 3. The camera follows the cursor to **Install Profile** at 3×; the click lands on the beat. 4. The status goes Not installed → Waiting → **Installed**, at 3.5×. 5. The second TV row follows. 6. The TV outline shows the Pigeon icon, then Apple TV calls. 7. A caption card: **"No typing on the TV. No Apple Configurator."** |
| 1:03–1:17 | Overrides | 1. Title card **"Change any response. No code."** 2. A close-up of the selected `/v2/watch-history 200` row. 3. The cursor clicks **Override response** at 3×. 4. A zoom-through into the Overrides editor. 5. A 3.5× close-up of the status digits rolling 200 → **500**. 6. *Slow (3 s)* is selected. 7. The "1 override on" banner, at 2.5×. 8. Back in Traffic: the red **500** row with its override tag, at 3×. 9. A caption card: **"Test the edge cases without touching the server."** |
| 1:17–1:25 | Composer | 1. A dove mask transition into the dark beat. 2. Title card **"A composer, built in."** on ash. 3. A 3× close-up of the cURL typing in. 4. The fields fill (the camera glides). 5. Send is pressed, at 3×. 6. **200 OK** and the JSON, at 2.5×. 7. A caption card: **"Paste a cURL. Edit. Send."** |
| 1:25–1:30 | End card | A dove mask transition back to ivory. The dove lands into the icon, with the second ripple. **"Pigeon"** writes on, then **"Inspect everything. Set up nothing."**, then **"For macOS"**. Hold for 1 s, then cut to ivory. |

All the on-screen words stay exactly as in the brief. Don't add any words.

## Audio: rebuild it

### What was wrong
- The water sounded like **waves**. The slow 0.1–0.4 Hz amplitude swells on band-passed noise are what
  ocean surf sounds like. Remove them.
- It sounded **cracked**. That's almost certainly clicks from discontinuities: grains or droplets
  starting or stopping without windows, filter coefficient jumps, or clipping or overflow when writing 16-bit.
  Find the cause and fix it, rather than masking it.

### The new water: a small stream, not the sea
- **Bubble synthesis** (the way real brooks sound): many tiny bubbles, each a sine at 400–1800 Hz whose
  pitch rises 10–30 % over its life. Each lasts 15–60 ms, with an exponential decay and a Hann-windowed
  start, so nothing clicks. Trigger them at random (Poisson) at 25–60 per second, at very low and varied
  amplitudes, panned across the stereo field.
- Under the bubbles, a bed of pink noise low-passed at about 1.2 kHz and high-passed at about 150 Hz,
  about 12 dB below the bubbles. Its level should be **steady**: at most ±1 dB of very slow variation, and
  no swells.
- No separate "droplet plinks".
- The water is audible in the open (0:00–0:09) and the end card, and drops to about −12 dB relative
  under the features. It must never sound like surf.

### Music: light and moving, still minimal
- 100 BPM, in D major. Use a soft, plucked, kalimba- or marimba-like voice for a simple repeating
  four-note figure on eighth notes: a sine plus a quiet second harmonic, with a 5 ms attack and a
  300–600 ms exponential decay. Add a warm pad under it (the existing pad, a few dB quieter, with no
  detune swell), and a soft sub note on beat 1 of each bar. Still no drums. At most, a very quiet
  filtered noise "shaker" tick on the off-beats in the feature sections, at −32 dB.
- **Structure:**
  - The hook (0:00–0:09) has only the water and a single held pad note.
  - The full figure starts on **"Not anymore."**
  - The texture thins for one bar before each title card, so each card "breathes".
  - The dark Composer beat drops the pad and keeps the pluck.
  - The end card resolves on a D major chord, and the water fades last.
- **UI sounds:** keep the three soft ticks (Install Profile, Override response, Send), and add one for the
  30:00 → 0:00 snap. Each is a 2–3 ms windowed click through a 3 kHz band-pass, at about −30 dB.

### Engineering rules (to stop the crackle)
- Do all processing in Float64. Write 24-bit WAV (`pcm_s24le`), and dither when converting.
- Every grain or note starts and ends with a window: an attack of at least 2 ms, and a release that
  reaches zero.
- Ramp any filter parameter changes over 20 ms or more, never step them.
- Use a soft limiter or soft clip on the mix bus. Keep true peaks below −3 dBTP and the integrated
  loudness at −16 to −18 LUFS, so it isn't too quiet on YouTube.
- **Check the result:**
  - Run `ffmpeg -i mix.wav -af "astats=metadata=1:reset=0" -f null -` and report the peak and the
    number of clipped samples (it must be 0).
  - Render a spectrogram (`ffmpeg -i mix.wav -lavfi showspectrumpic=s=1920x600 spec.png`) and look at it
    for vertical lines, which are clicks.
  - Listen-check by extracting a few 5-second clips around the transitions and looking at their waveforms
    (`showwavespic`).

## How to check it before you report back
- Render stills at the tightest close-up of each feature, at a title card and at the middle of each dove
  mask transition. Look at each one: the text is sharp at 3.5×, nothing is clipped, and the edges of the
  masks are clean.
- Step through the render at 0.5-second intervals: no shot is held longer than about 3 s, and no frame is
  empty or blank.
- Check the length with ffprobe: still 90.0 s, 1920×1080, 30 fps.
- Report what changed, the LUFS and true peak, the number of clipped samples, and anything you couldn't
  do.
