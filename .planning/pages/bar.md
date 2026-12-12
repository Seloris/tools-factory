# Bar

Route: in-game row of the SeloBar addon, always on screen · Domain: none

The player keeps RestedXP, Stockpile and the game's sound at hand in World of Warcraft, beside Ellesmere UI's micro menu. Reference mockup: [2026-12-12-macro-buttons.html](../mockups/2026-12-12-macro-buttons.html).

## The row

- **FR-01** — A row of three fixed buttons (RestedXP, Stockpile, volume) is on screen at all times, in and out of combat, with the look of Ellesmere UI's micro menu; the icon under the mouse turns blue and its tooltip shows the button's name, its state and what each click does now.
- **FR-02** — At first the row sticks to the right edge of Ellesmere UI's bar holding the micro menu, following it; without that bar it is at the bottom centre of the screen.
- **FR-03** — Shift + dragging any of the three buttons moves the row, inside the screen, under a gold frame shown during the move only, and the position is kept across sessions; Shift + left click without dragging does nothing.
- **FR-09** — When RestedXP or Stockpile is not loaded, its icon is greyed, under the mouse too, and its tooltip says « RestedXP n'est pas chargé. » or « Stockpile n'est pas chargé. », which every click it answers to writes in the chat after « Selo: Bar : », with no error; the other buttons work as usual.

## RestedXP

- **FR-04** — Clicking the RestedXP button shows or hides all of RestedXP, as its own show / hide does; in combat RestedXP leaves its item and target windows as they are, which the game forbids to touch.
- **FR-05** — A blue line under the RestedXP icon says it is shown, at once even when it was shown or hidden from RestedXP itself; the tooltip reads « Clic : cacher » or « Clic : afficher » accordingly.

## Stockpile

- **FR-06** — Left click on the Stockpile button (a gavel) opens Stockpile's main window on the last used tab, or closes it when open; a blue line under the icon says it is open.
- **FR-07** — Right click opens the window of the flip in progress at its step, or of a flip just done (step 6), and closes it whenever it is open; with no flip and no such window nothing opens and the chat says « Selo: Bar : aucun flip en cours. ».
- **FR-08** — A gold dot on the Stockpile icon, and « Flip en cours : étape N sur 5 » in its tooltip, say a flip is in progress (steps 1 to 5, not a done one, for which the tooltip says « Flip terminé »); without a flip the tooltip says « Aucun flip en cours »; the dot is read again when one of Stockpile's two windows opens or closes and when the mouse enters the button.

## Volume

- **FR-10** — The volume button shows the game's master volume in percent above its speaker; the wheel changes it by 1 point per notch, by 10 with Shift, between 0 and 100 %, muted or not, without unmuting.
- **FR-11** — Left click on it mutes or unmutes the whole game; muted, the speaker is red and crossed out and the percentage grey, under the mouse too, and the tooltip adds « (son coupé) ».
- **FR-12** — Right click on it moves the game's sound to the next real output device, from the last back to the first (a cut of about a second); from the system default, or a device that is gone, it goes to the first real one; the tooltip names the source in use, « Système par défaut » included (also for a device that is gone), in blue from a change until the mouse leaves; with no other device it does nothing, without a cut, and the tooltip says « Aucune autre source ».
- **FR-13** — Shift + right click on it opens above the button the list of the real devices, read again each time, the one in use marked; picking one uses it and closes the list, Escape or a click elsewhere closes it unchanged; the tooltip hides while it opens; with no real device nothing opens.
- **FR-14** — The volume button and its open tooltip follow at once a change of volume, mute or device made anywhere (Ctrl+M, the game's options, another addon).
- **FR-16** — Each output device, the system default included (a device that is gone counts as it), keeps its own volume, for every character and across sessions: the wheel saves the new volume for the device in use, and choosing another device from the button applies that device's volume at once, muted or not, without unmuting; a device with none yet keeps the current volume, which becomes its own. Devices are known by name, so plugging or unplugging one mixes nothing up, and two of the same name share one volume; a volume changed outside the addon is not saved over a device's own.

## Addon list

- **FR-15** — The game's addon list shows the addon as « Selo: Bar », nested under the « Selo » line.

## Non-goals

- Settings, a window, a slash command, macro text or buttons to add: built for one person, three fixed buttons.
- Going back to the system default output from the button: real devices only.

Retired:
