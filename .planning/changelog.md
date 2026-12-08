# Changelog

What changed in the application, for someone who reads no spec. One entry per piece of work that reaches the base branch, written by the work's last commit; never edited afterwards. Newest day first, newest entry first under its day. Format: `- {Added|Changed|Fixed} — {one or two sentences from the user's side: what they can now see or do}.`, then ` ([blueprint](blueprints/{file}))` for a blueprint's work.

## 2026-12-08
- Added — Stockpile's Flip tab has a Rescan button beside Scan: it searches again only the items of the last scan of the auction house you stand at, with a count and a Stop; and on the Deals tab each sell card has a box to choose how many to post, the rest staying in your bags.
- Added — Stockpile's lists (Goods, Deals and Flip) now group items under Plants, Elixirs, Misc and Equipment headers showing their item count; click a header to fold or unfold it, and the window remembers it.
- Added — Stockpile's Copy to TSM button gives a TradeSkillMaster group of all your tracked goods in two steps: press Ctrl+C in the box it opens, then in TSM, Groups, Import, paste; it imports as the group Selo Stockpile (delete the old one first to refresh it).
- Changed — The game's addon list now shows one collapsible « Selo » line, with « Selo: Volume » and « Selo: Stockpile » nested under it; keep Selo enabled, since the two addons load only with it.
- Added — Stockpile's new Flip tab finds goods to buy cheap at the neutral Blackwater auction house and resell at your faction's: click Scan at each auction house (any character, scans are shared), and it lists the flips best first, with the price to beat, how many to buy and the profit after the cut, under sales and profit rules you can edit; click a line to search the item.
- Changed — Stockpile is now a buy-low, sell-high trading assistant: give each item a buy price, a sell price and a target stock (or let Suggest from TSM fill them), and the Deals tab tells you what to buy and what to sell right now, with one-click Buy and Post; the dated selling plan is gone, and items you already tracked wait on « Set prices ».
- Fixed — SeloVolume and SeloStockpile no longer show as Incompatible in the WoW Forever addon list: they load without ticking « Load out of date AddOns », and Stockpile's one-click posts last 24 hours there instead of 8.
- Changed — The two World of Warcraft addons are now named SeloVolume and SeloStockpile in the game's addon list; their settings and stockpile carry over, /volume and /stockpile stay the same, and delete the old WowVolume and Stockpile folders under AddOns, game closed, before starting the game again, or the old copies keep overwriting the new ones' settings.

## 2026-12-04
- Added — New World of Warcraft addon Stockpile: type /stockpile to track the goods you stockpile on all your characters, see what they cost, what they sell for today and your profit (prices from TradeSkillMaster), and follow a selling plan in thirds across three selling days, with Sell, Fetch, Hold and Buy advice and one-click posting.
- Added — The Volume addon: a window opened from the minimap's addon menu or `/volume` sets the game's master volume, mutes the game and picks the audio output device; a slim mini bar keeps the volume and the mute on screen, and the addon remembers its mode and positions.
