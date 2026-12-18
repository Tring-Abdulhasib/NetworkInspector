# Production brief: Pigeon launch video (90 s, YouTube 16:9)

You are building a 90-second product launch video for **Pigeon**, a macOS network inspector. The app's
source is in this repository (`/Users/abdul/Projects/NetworkInspector`). Build the video in code with
**Remotion** (React to MP4) and render it on this Mac. Node 25 and ffmpeg are already installed.

Read this whole brief before you start. When something here conflicts with your own taste, follow the brief.
When the brief says "subtle", it means it: if you're unsure whether an effect is too much, make it smaller
or remove it.

---

## 1. Deliverables

- `marketing/launch-video/`: the Remotion project. Give it its own `.gitignore` for `node_modules/` and `out/`.
- `marketing/launch-video/out/pigeon-launch.mp4`: 1920×1080, 30 fps, H.264 (CRF 18 or better), AAC
  stereo audio at 48 kHz. Exactly 90.0 s (2700 frames).
- `marketing/launch-video/out/stills/`: one PNG per scene, taken at the moment when the scene is settled.
- `marketing/launch-video/out/audio/`: the music bed and the water layer as separate WAV files, plus the
  final mix.
- Don't commit anything to git, and don't push.

## 2. Tone and style

Follow the format of a modern AI-company product launch film: calm, confident and minimal. A few words
on screen at a time, plenty of empty space, slow easing, one idea per scene, and the product UI shown big
and crisp. No hype, no exclamation marks, no lens flares, no shaky camera, no glitch effects, no particle
explosions.

- Don't use any other company's logo, wordmark, brand colours or proprietary fonts. The look must be
  Pigeon's own.
- **Motion:** use `spring()` with high damping (no bounce) or cubic-bezier ease-out curves (for example
  `0.22, 1, 0.36, 1`). Elements ease in over 18–30 frames. Text fades up 12–20 px with opacity. Hold
  each headline still for at least 1.5 s before it leaves.
- **Camera:** slow push-ins on the app window (scale 1.00 to 1.04 over a scene). Use at most one gentle
  3D tilt (`perspective` 2000 px, at most 6° of rotation) per scene, and none in most scenes.
- **Transitions:** cross-dissolves of 12–18 frames, or the dove passing (section 5). No wipes or spins.

## 3. Colour and type (from the app's `NetworkInspector/Theme.swift`)

| Token | Hex | Use in the video |
|---|---|---|
| Deep ash | `#2B3340` | Main background of the film, the app's rail |
| Darker ash | `#20262F` / `#181D24` | Background gradient stops, vignettes |
| Ash | `#4D5969` | Secondary surfaces, the icon tile |
| Ink | `#333B47` | Fields in dark UI |
| Ivory | `#F2EDE0` | Headlines, the dove, highlights |
| Ivory shade | `#D4CFC2` | Secondary text on dark |
| Rail text | `#B9B4A8` | Captions |
| White | `#FFFFFF` | Light-mode app window background |
| Chrome / card2 | `#FAF8F2` / `#F7F4EC` | Light-mode panels |
| Line | `#E7E2D6` / `#CFC9BB` | Hairlines in light mode |
| OK green | `#2F7D55` (on `#E6F2EA`) | 2xx status, "Installed" |
| Warn amber | `#A86412` (on `#FAF0DC`) | 4xx, "Waiting" |
| Bad red | `#C2413A` (on `#FBE9E6`) | 5xx, failures |
| Info blue | `#3767A6` (on `#E6EEF8`) | 3xx, links |

- The film's background is a soft vertical gradient from `#2B3340` to `#20262F`, with a very faint radial
  ivory glow (4–6 % opacity) behind the subject, like the light in the app icon.
- Show the app window in **light mode** (white and ivory) floating on the dark ash background, with a soft
  shadow (0 40 px 120 px, black at 35 %) and 14 px corner radius. Switch to dark mode once, for the
  Composer scene, to show both themes.
- **Fonts**, loaded with `@remotion/google-fonts`. Headlines use **Source Serif 4** (weights 400 and 500,
  letter-spacing −0.01 em, 64–84 px). The UI and small captions use **Inter**, standing in for SF Pro
  (UI text 12–16 px at 1×, scaled with the window; captions 22–26 px). Code and URLs use **JetBrains Mono**.
- Headlines are ivory on dark. Secondary lines use `#D4CFC2` at 85 % opacity.

## 4. The app UI: rebuild it as React components

Don't use screenshots. Rebuild the UI as React components so each part can animate. Copy the layout and
the labels from the Swift views; the exact strings are listed below. Keep it faithful but simplified: show
only what each scene needs.

**Window shell (used in every UI scene)**
- 1440×900 logical size, scaled to fit. A hidden title bar with the three traffic-light dots at the top
  left (muted: `#E0DCD2` circles, no saturated colours).
- **Rail** on the left, 64 px wide, `#2B3340`: four icons with labels **Traffic, Composer, Overrides,
  Setup**. The selected item gets ivory text on `rgba(242,237,224,0.13)`. Traffic has a small green dot
  while recording. The appearance button sits at the bottom.
- Screen header: a 16 px semibold title, a 12 px grey subtitle, and outlined buttons on the right (6 px
  radius, 1 px `#CFC9BB` border). Filled buttons are deep ash with ivory text.
- Panels: 10 px radius, 1 px `#E7E2D6` border, a 34 px title bar in `#F7F4EC` with a 12 px semibold
  title, and rows separated by hairlines.

**Traffic rows** (used for the "live traffic" moments): a status code in its tone colour (monospaced,
semibold), the method, host and path, and the duration on the right. Use believable sample calls, for
example `GET api.streamly.app /v2/home 200 142 ms`, `POST api.streamly.app /graphql · GetUserProfile 200`,
`GET cdn.streamly.app /posters/… 200`, `POST events.streamly.app /collect 204`. Use a made-up app called
**Streamly**, never a real company's domain.

**Setup screen:** a 230 px sidebar on `#FAF8F2` with the title "Setup", the subtitle *"Pigeon changes
nothing in your apps."*, and the sections **Proxy, This Mac, Simulators, iPhone & Apple TV, Apple TV
install, Decryption, AI agents**, each with a small state line on the right.

## 5. The dove

Pigeon's icon is an ivory carrier pigeon in flight (see `NetworkInspector/Assets.xcassets/AppIcon.appiconset/icon_512x512.png`
and the vector drawing in `Scripts/make-icon.swift`).

- Turn the bird from `Scripts/make-icon.swift` into SVG paths: the body, the near wing, the far wing and
  the tail, each as a separate `<path>`, so the wings can move. Then draw a **silhouette version** in
  ivory with no engraving detail.
- The dove appears **only between scenes**, four or five times in the whole film, never over a headline or
  over UI that's being read.
- Keep it small: 80–140 px wide, ivory at 35–55 % opacity, with 0.5 px of blur at most.
- Each pass takes 1.0–1.6 s and follows a gentle arc across part of the frame (not always left to right;
  vary it). Wing beat: rotate the near and far wings ±12–18° around the shoulder at about 2.5 beats per
  second. Glide (no beat) for the last third of each pass.
- The dove can lead into the next scene: its flight path ends where the next headline appears, and the
  headline fades in as the dove fades out.
- In the **opening** it flies once across a dark, empty frame. In the **closing** it flies into the app
  icon and becomes the pigeon on the stamp (a cross-fade from the silhouette to the real icon).

## 6. Water

The water theme should be felt more than seen.

- **Visual:** a slow, almost invisible caustic or ripple texture on the background (an SVG
  `feTurbulence` plus `feDisplacementMap`, or a fragment shader), ivory at 2–4 % opacity, drifting slowly.
  It must never compete with the UI. It's strongest in the cold open and the outro, and nearly gone
  during the feature scenes.
- Twice in the film, a single soft ripple ring spreads out from a point and fades over 1.5 s: once when
  Pigeon is revealed, and once on the final logo. No other ripples.

## 7. Audio

Synthesise all audio yourself, with ffmpeg filters or an offline Node script that writes WAV. **Don't
download any music, samples or sound effects.** Keep it quiet and sparse: "less music".

- **Water layer:** a gentle stream. Use brown or pink noise, band-passed around 300 Hz–3 kHz, with slow
  random amplitude movement (0.1–0.4 Hz) so it sounds like flowing water rather than hiss. Add a few
  sparse, soft droplet "plinks" (short sine blips at 1.2–2.5 kHz with fast decay), about one every 4–8
  seconds. Never rhythmic.
- **Music bed:** a slow, warm pad in D major or A major: three or four chords, each 8–12 s long, made of
  soft sine and triangle tones with a slow attack (2 s) and long release. Add a little reverb (`aecho`
  with low decay values, or a convolution of your own). No drums, no percussion, no melody hook. A single
  soft high note (a celesta-like sine with a quick attack) can mark the "Not anymore." line and the
  logo, and nowhere else.
- **Structure:** the first 12 s (the problem) has only the water layer and one low, unresolved drone.
  The pad comes in at "Not anymore." It's fullest, but still quiet, during the feature scenes. It thins
  out under the outro and ends on a resolved chord with the water fading last.
- **Mix:** an integrated loudness of about −20 LUFS (check it with `ffmpeg -af ebur128`). Peaks below
  −3 dBFS. The water sits about 6 dB under the pad during the features and comes up during the open and
  close. Fade in over 1 s and out over 3 s.
- **UI sounds:** only a very quiet soft tick (−30 dB) on the three key clicks (Install Profile, Override
  response, Send). Nothing else.

## 8. Script and storyboard (2700 frames at 30 fps)

The on-screen text below is final. Don't add words. The timings can move by ±1 s to fit the motion,
but the total must stay 90.0 s.

### Scene 1: Cold open (0:00–0:04, frames 0–120)
An empty dark ash frame with the faint water texture. The dove makes its first pass, high and slow, then
it's gone. The water layer fades in.

### Scene 2: The problem (0:04–0:12, frames 120–360)
- A centred headline fades up: **"Tired of restarting Charles every 30 minutes?"**
- Behind it, out of focus (12 px blur, 20 % opacity), an abstract, crowded, greyed-out proxy window: lots
  of tiny columns, nested trees and toolbars. It's generic and **must not copy Charles's real UI or
  icon**. It reads as "busy and dated" only because it's out of focus.
- After 2.5 s the headline is replaced by a second line: **"Cluttered windows. Dated UI. Setup that never sticks."**
- A small "30:00" timer in the corner counts down quickly to "0:00" and the cluttered window fades out.
  This is the one playful touch in this scene.

### Scene 3: Not anymore (0:12–0:18, frames 360–540)
- The frame goes calm. **"Not anymore."** appears alone, then the soft high note plays.
- The dove passes and the Pigeon icon (the real PNG) settles in the centre at 220 px, with the one ripple
  ring behind it.
- Under the icon: **"Meet Pigeon."**, then a smaller line: **"A network inspector for Mac that sets itself up."**

### Scene 4: The app arrives (0:18–0:24, frames 540–720)
- The app window rises from below (a translate of 60 px plus a fade) and settles with a slow push-in,
  showing the **Traffic** screen. The traffic rows stream in one by one (one every 4–6 frames, with a
  slight stagger and soft fade), each status code in its colour.
- The caption at the bottom left: **"Clean. Calm. Built for Mac."**

### Scene 5: Simulators set themselves up (0:24–0:38, frames 720–1140)
- The headline at the top: **"Every simulator. Zero setup."**
- The window cross-fades to **Setup › Simulators**. A panel holds the toggle **"Install the certificate in
  booted simulators automatically"**, which switches on (a smooth 8-frame toggle).
- Three simulator rows appear one at a time: *iPhone 17 Pro · iOS 26*, *iPad Air · iPadOS 26*,
  *Apple TV 4K · tvOS 26*. Each shows a small spinner, then a green check with "Certificate installed",
  staggered by 0.6 s.
- A corner of the Traffic list slides in at the right with calls tagged by each simulator, to show the
  traffic flowing.
- The secondary line: **"Boot a simulator. Pigeon does the rest."**

### Scene 6: iPhone, by QR code (0:38–0:52, frames 1140–1560)
- The headline: **"Your iPhone. One scan."**
- **Setup › iPhone & Apple TV**: a panel with a QR code (a real, generated QR code of
  `http://192.168.1.24:9090/iphone` or similar sample address) and the caption *"iPhone: scan, open in
  Safari"*.
- A simple, flat iPhone outline (ivory hairline, no Apple product render, no logos) slides in from the
  right. A thin scan line passes over the QR code. The phone screen shows "Pigeon profile · Install",
  then a green check.
- Back in the window, new traffic rows arrive tagged **iPhone**.
- The secondary line, small: **"Install the profile, trust it once, done."** Keep this honest: trusting the
  certificate on the device is the one step Apple doesn't allow any tool to automate.

### Scene 7: Apple TV, one click (0:52–1:05, frames 1560–1950)
- The headline: **"Apple TV. One click."**
- **Setup › Apple TV install**: a list of paired TVs, for example *Living Room · tvOS 26* (Not installed)
  and *Office · tvOS 26* (Not installed).
- The cursor (a simple macOS arrow, ivory outlined) glides to **Install Profile** and clicks, with the
  soft tick. The row goes *Not installed* → *Waiting* (amber) → **Installed** (green). The second TV
  follows a beat later.
- A minimal TV outline (a flat rectangle on a thin stand, no brand) beside the window briefly shows the
  Pigeon icon, then calls tagged **Apple TV** appear.
- The secondary line: **"No typing on the TV. No Apple Configurator."**

### Scene 8: Overrides (1:05–1:18, frames 1950–2340)
- The headline: **"Change any response. No code."**
- In **Traffic**, a call is selected: `GET api.streamly.app /v2/watch-history 200`. The cursor clicks
  **Override response** (with the tick).
- **Overrides** opens with three panels: **Rule** (Name: *"WatchHistory fails with 500"*, On), **Match**
  (Method GET, Host contains `api.streamly.app`, Path contains `/v2/watch-history`) and **Respond with**
  (Action: Local response, Status, Delay with the *None* and *Slow (3 s)* presets, and Body JSON).
- The status number changes from 200 to **500** (the digits roll), *Slow (3 s)* is selected, and a slim
  banner slides in at the top of the window: "1 override on".
- Back in Traffic, the next matching call comes back **500**, in red, with an "override" tag.
- The secondary line: **"Test the edge cases without touching the server."**

### Scene 9: The Composer (1:18–1:26, frames 2340–2580)
- The headline: **"A composer, built in."**
- The window switches to **dark mode** with a soft 20-frame cross-fade, then to **Composer**.
- A cURL command types itself into the address field (about 40 characters per second, monospaced):
  `curl -X POST https://api.streamly.app/graphql -H 'Content-Type: application/json' …`
- The method, URL, headers and body fields fill in. The cursor presses **Send** (with the tick). The
  response panel shows **200 OK** in green with a short syntax-highlighted JSON body. Use the code
  colours from the theme: strings `#9FD4B0`, numbers `#9DBFEA`, literals `#C9A8E6` on dark.
- The secondary line: **"Paste a cURL. Edit. Send."**

### Scene 10: Outro (1:26–1:30, frames 2580–2700)
- The window gently scales down and fades. The water texture returns a little.
- The dove makes its last pass and flies into the centre, where it cross-fades into the Pigeon icon
  (160 px), with the second and final ripple ring.
- Under the icon: **"Pigeon"** (serif, 72 px), then **"Inspect everything. Set up nothing."**, then a
  small line: **"For macOS"**.
- Hold for 1.5 s, then fade to the background colour. The audio resolves and the water fades last.

## 9. How to build it

1. Create the project with `npx create-video@latest --blank` in `marketing/launch-video`, or set it up by
   hand with `remotion`, `@remotion/cli` and `@remotion/google-fonts`. Use TypeScript.
2. Structure: `src/theme.ts` (the tokens above), `src/ui/` (Window, Rail, Panel, PanelRow, TrafficRow,
   Toggle, Button, Cursor, QR, Devices), `src/dove/` (Dove.tsx, with its paths taken from the icon
   script), `src/fx/` (WaterTexture, Ripple), `src/scenes/Scene01…Scene10.tsx` and `src/Video.tsx`,
   which puts the scenes in a `<Series>` or `<Sequence>` timeline.
3. Generate the QR code with the `qrcode` npm package and render it as SVG.
4. Write the audio with a script in `scripts/make-audio.mjs` (or ffmpeg commands in `scripts/make-audio.sh`)
   that writes the WAVs to `out/audio/`. Load the mix with `<Audio>`.
5. Render it: `npx remotion render src/index.ts PigeonLaunch out/pigeon-launch.mp4 --codec h264 --crf 18`.

## 10. Review it before you report back

- Render a still at the settled moment of each scene (`npx remotion still … --frame=N`) and **look at
  each one**. Check that the text is spelled correctly, nothing is clipped, the headlines are centred,
  there's enough contrast, and the dove isn't over any text.
- Watch the whole render once from start to finish (or step through it at 1-second intervals) for jumps,
  flicker and timing.
- Measure the loudness with `ffmpeg -i out/pigeon-launch.mp4 -af ebur128 -f null -` and report the
  integrated LUFS and the true peak.
- Check the length with `ffprobe`: 90.0 s, 1920×1080, 30 fps.
- Report: the path to the MP4, the stills, the loudness numbers, anything you simplified or left out,
  and anything that looked off.

## 11. Don'ts

- Don't add features, claims or words that aren't in this brief. Don't say "fastest", "best" or "#1", and
  make no performance claims.
- Don't recreate Charles's (or any other product's) real interface, icon or logo.
- Don't use Apple product renders or Apple logos. Device outlines stay flat and generic.
- Don't download stock footage, music, sound effects or fonts from anywhere except npm and
  `@remotion/google-fonts`.
- Don't use bright or saturated colours outside the status tones above.
- Don't let the dove appear more than five times, and keep it small.
