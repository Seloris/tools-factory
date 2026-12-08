# Volume window

Route: in-game window of the SeloVolume addon (`/volume`) · Domain: none

The player opens this window in World of Warcraft to set the game's master volume, mute the game and pick the audio output device without going through the game's options; a slim mini bar keeps the volume and the mute at hand on screen.

## Opening

- **FR-01** — The addon has an entry in the minimap's addon menu, always present; clicking it opens the full window when it is closed and closes it otherwise.
- **FR-02** — Hovering that entry shows a tooltip titled « Volume », the current master volume in percent (and « son coupé » while the game is muted) and the click hint.
- **FR-03** — The chat command `/volume`, and its alias `/wv`, open the full window when it is closed and close it otherwise.
- **FR-04** — `/volume mini` (or `/wv mini`) switches from the mini bar to the full window, and from anything else to the mini bar.
- **FR-05** — Opening the full window while the mini bar is shown (menu entry or `/volume`) hides the mini bar, so that only one of the two is on screen at a time.
- **FR-06** — Escape closes the full window; it never hides the mini bar.
- **FR-19** — The game's addon list shows the addon as « Selo: Volume », nested under the collapsible « Selo » line (it loads only while Selo is enabled), and it keeps the mode and positions saved under its former name, WowVolume.

## Full window

- **FR-07** — The window is titled « Volume », moves by dragging its title bar, stays inside the screen, and has a close button and a « - » button that switches to the mini bar.
- **FR-08** — The « Volume principal » slider sets the game's master volume from 0 to 100 % by steps of 5 %, with ‹ and › buttons that lower and raise it by 5 %, and the value shown in percent beside its label.
- **FR-09** — The « Couper le son » checkbox mutes and unmutes the whole game, the same switch as the game's own Ctrl+M.
- **FR-10** — While the game is muted, the volume slider and its value show greyed; the slider still sets the volume and does not unmute the game.
- **FR-11** — The « Périphérique de sortie » dropdown shows the current audio output device and lists the devices the game offers, read again each time the list opens, the current one marked.
- **FR-12** — Picking another device makes the game use it at once, restarting the game's sound (a short cut of about a second).

## Mini bar

- **FR-13** — The mini bar is a slim, half-transparent bar without title: a speaker icon, a volume slider (steps of 5 %), the value in percent and a « + » button that switches back to the full window.
- **FR-14** — Clicking the speaker mutes or unmutes the game; the icon shows a muted speaker and the slider and value show greyed while the game is muted, the slider still setting the volume.
- **FR-15** — The mini bar stays on screen, in and out of combat, until the player switches back to the full window; it moves by dragging.

## Everywhere

- **FR-16** — The window and the mini bar follow a change of volume or mute made outside them (Ctrl+M, the game's options, another addon) at once, so that what they show is always the game's state.
- **FR-17** — The full window and the mini bar each keep their own position across sessions and reloads.
- **FR-18** — A session that ended with the mini bar shown starts with the mini bar shown; otherwise the full window starts closed.

## Non-goals

- Volumes other than the master volume (effects, music, ambience, dialog): not in this version.
- A separate minimap button, or an option to hide the addon menu entry: the addon menu entry is the one access besides the command.
- The device dropdown in the mini bar: the mini bar stays slim.

Retired:
