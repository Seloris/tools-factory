# Target

Route: in-game window of the SeloTarget addon, /selotarget · Domain: none

The player farms in World of Warcraft the mobs picked in Farm Ticker, with a small window that targets and marks them.

## The window

- **FR-01** — `/selotarget` opens and closes a small window, « Targets », one line per ticked mob in the list's order: its raid mark and its whole name; its List and Import buttons open the mob list and the import box, its ✕ closes it.
- **FR-02** — The window shows at most 12 lines, the mouse wheel reaching the others out of combat; with no mob imported, or none ticked, it says so and names the button to use.
- **FR-06** — The window moves by dragging its title, out of combat, inside the screen.
- **FR-11** — In combat the window stays as it is, its lines still clickable: opening or closing it, a tick, a mark or an import asked then is kept, announced once per combat in the chat, and shows in the window when combat ends; two `/selotarget` in one combat cancel out.
- **FR-12** — The list, the ticks, the marks and the window's position are kept between sessions, for every character of the account; the window is closed at login.

## The click on a line

- **FR-03** — One left click on a line, with no Shift, Ctrl or Alt held, targets the mob of exactly that name and puts the line's mark on it; a second click on the same mob keeps the mark.
- **FR-04** — The click first clears the current target, so that when no such mob is in range nothing is targeted and no mark is placed, on the previous target or on any other unit.
- **FR-05** — The mark goes only on a living unit the player can attack: a corpse, a friendly player or a friendly pet of the same name gets none.

## The import box

- **FR-07** — The import box takes the text pasted from Farm Ticker, in the format of `farm-board` FR-16, spaces around the number or the name dropped; a valid text replaces the whole list, every mob ticked with its default mark, and a message gives the number of mobs.
- **FR-08** — An empty text, a wrong first line, no mob, or one line that cannot be used (no number, a number seen twice, no name, a name the game's macros cannot carry) imports nothing: a message in the box says what is wrong, with the line's number, and the current list stays.

## The mob list

- **FR-09** — The mob list shows every imported mob with a checkbox, which puts it in or out of the window, its mark and its name; a click on the mark opens the choice of the 8 raid marks, the current one ticked.
- **FR-10** — The default marks follow the whole list's order, star, circle, diamond, triangle, moon, square, cross, skull, then star again; ticking or unticking a mob changes no mark.

## Addon list

- **FR-13** — The game's addon list shows the addon as « Selo: Target », nested under the « Selo » line.

## Non-goals

- Targeting without a click, detecting or announcing nearby mobs, a map.
- A game client in another language than English: the exported names are the English ones.

Retired:
