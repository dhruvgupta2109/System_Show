# Poke Show

A native macOS desktop ocean with Magikarp, Gyarados, Lapras, Mantine, and Finizen. Water moves across the bottom of the display, about 20 logical points above the Dock. Pokémon jump at independent random intervals, bend their fins and tails, and splash back beneath the moving surface.

Gyarados, Lapras, and Mantine use textured, skinned Pokémon models with their actual skeletons. Gyarados's snout follows an exact parabola with a horizontal heading at the apex, and its body joints follow the same arc at fixed spacing. The tail stays submerged until the head has dived back in, then follows that arc into the water. Gyarados keeps the original model's proportions with one uniform scale. A lower, wider breach keeps its small desktop footprint and gives the neck and body room to turn naturally. Joint pivots remain connected throughout the dive. Lapras and Mantine retain their 20% size increase. Lapras moves its neck and four flippers; Mantine bends its wing joints as it beats and glides. Magikarp and Finizen retain their original illustration-based animation.

Empty areas of the overlay pass clicks through to your apps and Dock. Click an airborne Pokémon to catch it, or click a floating Poké Ball to release its occupant. Poke Show lives in the menu bar under a **wave icon**, runs offline, and needs macOS 13 or later. It uses Swift, Cocoa, SpriteKit, SceneKit, and Metal with no third-party runtime dependencies.

## Start the installed app

```sh
open "$HOME/Applications/PokeShow.app"
```

There is no normal app window or extra Dock icon. Look for the wave icon in the macOS menu bar. Use **Quit Poke Show** in that menu to stop it.

## Capture and release

1. Open **wave menu → Preview One Pokémon → Lapras** (or choose any of the five species).
2. Click its visible body while it is above the water. A Poké Ball flies up, opens, and pulls the Pokémon inside with a red energy beam and particles.
3. Watch the closed ball fall, splash down, and settle partly beneath the surface. It rocks, bobs with the waves, and drifts sideways. You can catch several Pokémon; other jumps and waves continue during the animation.
4. Click the visible part of that floating ball. It opens with a release burst; the same Pokémon emerges from it, leaps, and dives into the water. The empty ball sinks away.
5. Repeat for Magikarp, Gyarados, Lapras, Mantine, and Finizen. Gyarados keeps its natural proportions and emerges head first.
6. Catch one more, then quit and reopen the app. Its occupied ball should still be floating. Click it to release the saved Pokémon.
7. Test **Pause/Resume** with occupied balls on the water. It freezes capture, drift, release, and the ocean together. Clicks during pause pass through.
8. Click and drag in empty desktop areas and use your Dock. Only visible Pokémon and occupied floating balls take a left click; the overlay never becomes the keyboard's key window.

Capture and release happen in the existing ocean, with no scene changes or cutscenes. Native accessibility buttons are labeled “Catch [Pokémon]” and “Release [Pokémon] from Poké Ball”. Each ball stores its Pokémon's identity, species, size, and pose variation. The collection supports up to 64 occupied balls. Captured models are unloaded once their capture finishes; they are reconstructed when released. Balls and their positions are saved locally, with no account or network access.

## Golden encounters

Golden Magikarp and Golden Gyarados each have an independent random appearance in every ten-minute window of active simulation time. Each appointment falls between 30 seconds and 9 minutes 30 seconds into its window, with a separate random stream for each species. They use the normal species' size, movement, and animations. A rare encounter waits for a free jump slot and for another Pokémon of the same species to finish. Pause, screen sleep, and lock freeze both timers; restarting the app starts fresh windows. Species disabled in the menu do not produce golden encounters, and skipped windows never build up a backlog.

Golden Magikarp uses official shiny artwork. Golden Gyarados uses a custom gold palette on the current skinned model. Capturing, saving, reopening, and releasing preserve a golden Pokémon's identity and appearance. Existing saved normal Pokémon remain compatible. Golden Pokémon always receive a gold-and-white Golden Ball, including golden captures saved by older versions. Normal captures randomly select an appropriate ball for their species, and the chosen design is saved with the Pokémon.

To test either golden Pokémon immediately, quit the running app from its wave menu, open a terminal in `Poke show`, and run:

```sh
zsh scripts/preview_golden.sh gyarados
```

The isolated preview holds the golden Pokémon above water. Click it to run capture, then click its floating ball to release it. Quit that preview from the wave menu and repeat with `magikarp`. These previews use temporary test settings and do not change your captured collection. After testing, quit the preview and restart the installed app with `open "$HOME/Applications/PokeShow.app"` for normal random encounters. The previews also save `test-output/golden-gyarados.png` and `test-output/golden-magikarp.png`.

## Stats, collection and field guide

Click the circular **i** button at the bottom-left of the ocean, or choose **Stats & Field Guide…** from the wave menu. It remains available while the ocean is paused. The panel opens as a normal keyboard-accessible utility window; closing it returns focus to the app you were using. The desktop ocean itself continues to pass empty-area clicks through.

- **Stats** offers All Time and This Session views: normal/golden sightings, captures and releases by species, ball use and current holdings by design, golden catches, active time, waves (automatic/manual), splashes, peak airborne/held counts, capture stages, next-wave and next-golden countdowns, and performance details. All-time counters are saved locally, starting with this version; older occupied balls remain included in current holdings.
- **Collection** shows every occupied ball with its Pokémon and variant image, ball design and animation stage. Release an individual Pokémon here, or use **Release All**. Release All includes captures still landing, queues them, resumes a paused ocean and staggers the normal emergence/dive animations. Other jumps wait while the release queue needs slots; the six-jump limit stays in place.
- **Info** contains compact illustrated tables with shared borders for all five species, both golden variants and all ten ball designs. It explains normal jump timing/heights, Water/Flying/Ice types, timed golden rarity, eligibility, exact per-capture percentages and approximate “1 in N” ball odds. Gyarados uses the usual illustrated artwork; its golden entry is a render of the actual golden model.
- **Options** contains pause/resume, normal previews, Show All Five, wave controls, activity, water height, species switches, economy mode and Dock tracking. These settings are shared with the wave menu.

## Poké Balls

The ball-design random stream is independent of Pokémon and wave timing. Every capture succeeds. Ball designs are preserved while opening/closing, falling, floating, reflecting on the water, saving, restarting and releasing. Golden captures always use the Golden Ball and never roll the normal pool. Old saves without a ball design load as a standard Poké Ball, or a Golden Ball for a golden occupant.

Normal capture probabilities (each species column totals 100%):

| Ball | Magikarp | Gyarados | Lapras | Mantine | Finizen |
| --- | --- | --- | --- | --- | --- |
| Poké Ball | 60% | 60% | 60% | 60% | 60% |
| Great Ball | 12% | 10% | 10% | 10% | 15% |
| Ultra Ball | — | 6% | 7% | 7% | — |
| Net Ball | 10% | 8% | 9% | 9% | 12% |
| Dive Ball | 8% | 7% | 8% | 8% | 10% |
| Lure Ball | 7% | 3% | — | — | — |
| Heavy Ball | — | 3% | 3% | 3% | — |
| Premier Ball | 2% | 2% | 2% | 2% | 2% |
| Luxury Ball | 1% | 1% | 1% | 1% | 1% |
| Golden Ball | Golden variant: 100% | Golden variant: 100% | — | — | — |

Net and Dive suit all five Water species. Lure is assigned to the fish/evolution pair. Heavy and Ultra are reserved for the larger species. The standard Poké Ball is selected for 60% of normal captures. Premier (1 in 50 normal captures) and Luxury (1 in 100) are rare universal designs. These are Poke Show's design-selection probabilities; the reference games' catch effects are used as themes. Designs and canonical uses are based on [Serebii's Poké Ball ItemDex](https://www.serebii.net/itemdex/list/pokeball.shtml). Weight references: [Gyarados](https://pokemondb.net/pokedex/gyarados), [Lapras](https://pokemondb.net/pokedex/lapras), [Mantine](https://pokemondb.net/pokedex/mantine).

To test the panel and ball designs:

1. Click **i**, open **Info**, and scroll through both illustrated tables. Check the per-species ball odds and guaranteed Golden Ball entry.
2. Open **Options**, preview a normal Pokémon and close the panel. Catch it; inspect its ball in **Collection**. Repeated catches should produce different eligible designs.
3. Catch several species and choose **Release All**. Each should emerge from its own ball and dive into the ocean. Repeat with the ocean paused; Release All should resume it.
4. Pause, then click **i** again. The panel should still open. Compare All Time and This Session counters; paused time should not advance.
5. Use the golden preview commands above to verify gold upper shells for both golden species. Quit and reopen the normal app with occupied balls to verify saved designs and all-time stats.

## Exact visual test

1. Launch the app with the command above. Watch the water across the full bottom edge. The Dock should remain visible above it.
2. Open the wave menu and choose **Preview One Pokémon → Gyarados**. Watch the head breach and dive, followed by the body and tail along the same path. Try **Lapras** to inspect its neck and flippers, then **Mantine** to inspect its wings. **Show All Five** is an explicit group demonstration.
3. Watch each creature leave and return through the wave surface. Its lower body should be hidden beneath the water. Takeoff and landing should produce droplets and spreading ripples.
4. Choose **Activity → Busy** and watch for overlapping jumps. Each species has its own random stream and next-appearance deadline. Startup is staggered and normal activity never launches a batch on one frame. Gyarados should appear less frequently than Magikarp. Only **Show All Five** and the optional `--showcase` mode intentionally group the species together.
5. Choose **Pause**, wait a few seconds, then **Resume**. Both the water and creatures should freeze and continue without a burst of missed jumps.
6. Click a Dock icon, click near the bottom of an app window, and type into that app. Empty areas should pass the click through, and the overlay should never take keyboard focus.
7. Try **Water Above Dock → 0 pt**, then **40 pt**, then restore **20 pt**. The surface should move smoothly to the new height.
8. In **Pokémon**, turn a species off, then on again. Random appearances should respect that choice. **Show All Five** intentionally demonstrates all species even if some are disabled.
9. Enable **Economy Mode · 30 fps**, then disable it to restore the preferred 60 fps. Activity, height, species, and economy settings are remembered after quitting and reopening.
10. Try changing the Dock size or enabling auto-hide in System Settings → Desktop & Dock. Hidden and side-mounted Docks use the last useful water height, initially about 90 points deep. **Enable Precise Dock Tracking…** offers optional Accessibility access for better Dock detection; the app works without it.
11. Lock and unlock the Mac, or let the display sleep and wake. The effect should recover. If paused before sleep, it should remain paused. If you use an external monitor, test moving the Dock there and disconnecting it.

## Travelling waves

Automatic waves are enabled by default. The first arrives after roughly 4–8 seconds, then a separate timer sends occasional rolling swells from left to right. Waves change the water surface itself, including Pokémon clipping and splash positions. Surface highlights and foam follow that boundary; the separate curl ornament above the crest has been removed.

Open **Waves** in the wave-icon menu:

- **Automatic Waves** starts or stops future automatic waves. A wave already crossing the screen finishes normally.
- **Send Wave Left → Right Now** sends a wave immediately.
- **Next Wave in … s** shows the timer's remaining simulation time when the menu opens.
- **Wave Timer** chooses Frequent (8–14 seconds), Natural (15–25 seconds), or Relaxed (30–50 seconds).
- **Wave Size** chooses Gentle, Rolling, or Surging.

These settings are remembered. Pause and sleep freeze the wave timer along with the rest of the ocean. Changing wave timing does not reset the Pokémon timers.

## Build and install from source

Run these commands from the `Poke show` folder:

```sh
zsh install.sh
open "$HOME/Applications/PokeShow.app"
```

The script builds an optimized native executable, bundles the artwork, creates the icon, applies a local ad-hoc signature, and installs the app in your user Applications folder. It also creates `dist/PokeShow.app` and a versioned ZIP. Quit an already running installed copy before reinstalling.

Apple's Command Line Tools supply everything needed. If they are missing on another Mac, install them once with `xcode-select --install`, finish Apple's installer, then rerun `install.sh`. Homebrew, Node, Python packages, API keys, and paid Apple developer accounts are not required.

To build and run directly from source:

```sh
zsh build.sh
```

For a repeating demonstration of all five species:

```sh
zsh build.sh --showcase
```

Quit other copies before launching a demonstration so two oceans do not overlap.

## Automated tests

Quit any running copy of Poke Show from its wave menu first. From the project folder, run:

```sh
zsh test.sh
```

This runs 27 core tests, packages the app, and runs four 16-second app tests: the desktop smoke test, normal capture/release, golden capture/release, and queued Release All. The tests exit by themselves. It exercises all five species, a complete Gyarados head/body/tail cycle, overlapping jumps, the menu's pause/resume actions, simulated wake while paused, water-height and economy controls, species toggles, wave controls, resource loading, and overlay configuration. It checks rendered pixels for the water and all three skinned models, verifies that the tail breaches after the head has reentered, and measures both skeleton attachment error and snout deviation from the parabola (each must stay below 0.05 points). It also verifies uniform model scale throughout the jump to catch stretched anatomy. It writes `test-output/smoke.json` and fails with a nonzero exit code if a check fails. Test mode does not change your saved settings or captured collection.

The capture/release test clicks visible targets through the same dispatcher as native mouse input for all five species. It checks landing, wave-following drift, pause/resume, record serialization, selective mouse routing, and that the exact same five Pokémon identities finish their release dives. It writes `test-output/interaction.json`. The golden version repeats that sequence with Golden Magikarp and Golden Gyarados, verifies rendered gold pixels, checks backward compatibility with older saved captures, and confirms both golden identities survive serialization and release. Its report is `test-output/golden-interaction.json`. These checks also verify ball identity/eligibility, golden-ball migration, saved ball design, lifetime counters, ten distinct rendered ball designs and the info target while paused. The Release All test exercises the same dashboard command, resumes a paused ocean, and verifies that all five identities finish their staggered dives; its report is `test-output/release-all.json`. Four ball tests check pool totals/restrictions, golden overrides, seeded selection frequencies and published odds. Four core golden-encounter tests simulate 100 ten-minute windows per species and cover independent scheduling, disabled species, occupied slots, retries, and missed-window handling.

The core checks cover the ballistic apex and return, moving-water entry detection, wave continuity, ripple decay, pause/wake timing, coordinates on monitors with different origins, Dock-height fallback, deterministic scheduling, concurrency limits, disabled species, and the Magikarp/Gyarados height distinction.

Additional checks cover arc-length sampling, fixed body spacing, connected joint lengths through the apex turn, the head-before-tail sequence in both directions, independent random streams for each species, staggered overlapping appearances, left-to-right wave travel, and wave timer start/stop and interval changes, floating-ball buoyancy and bounds, and transparent-pixel hit rejection.

The automatic checks do not physically lock the computer, move the Dock, change monitors, or click your other apps. Use the visual steps above for those behaviors.

For an isolated diagnosis without showing the overlay:

```sh
"$HOME/Applications/PokeShow.app/Contents/MacOS/PokeShow" --diagnose
```

For a repeatable transparent preview PNG:

```sh
mkdir -p test-output
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --render-preview "$PWD/test-output/preview.png"
open test-output/preview.png
```

For six repeatable frames through one animation:

```sh
zsh scripts/preview_animation.sh gyarados
```

Use `lapras` or `mantine` to inspect the other articulated creatures. For a single frame with a travelling wave:

```sh
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --preview-species gyarados \
  --preview-time 4.8 --preview-wave --render-preview "$PWD/test-output/wave.png"
```

For capture, floating, or release animation frames:

```sh
dist/PokeShow.app/Contents/MacOS/PokeShow --seed 42 --preview-species lapras \
  --preview-time 1.1 --interaction-stage capture --render-preview "$PWD/test-output/capture.png"
```

Replace `capture` with `floating` or `release`. Add `--preview-hold` to keep an isolated preview on screen; clicking a target starts its interaction and resumes the simulation.

## Project structure

`Sources/PokeShowCore` contains the independent simulation math and scheduling. `Sources/PokeShow` contains the overlay, Dock detection, ocean shader, waterline clipping, animated Pokémon, splashes, settings, menu controls, and bundled artwork. `Tests/PokeShowCoreTests` contains the core checks. `PLAN.md` records the design, and `ASSETS.md` records artwork origins.

The water targets 60 fps, with 30 fps available in Economy Mode. The skinned models render through Metal at up to 30 fps and share the same animated waterline mask. At most six jumps, 240 droplets, 24 ripple rings, and six surface disturbances are retained. The first version renders on one display and follows the Dock when it can detect it; without exact Dock detection, it falls back to the primary display.

The converted USDZ models and textures are already bundled. Rebuilding those assets is optional and uses Blender 5:

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
  --disable-autoexec --python scripts/prepare_models.py
```

Original model files, texture sources, and SHA-256 hashes are retained in `assets-source/models`. Blender is not needed to build or run the app.

If substantial code from Winter Is Coming is reused, retain its MIT copyright and license notice. The notice is included in `LICENSE`; Pokémon artwork has separate ownership as described in `ASSETS.md`.
