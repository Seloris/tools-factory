local _, ns = ...

-- English only: the person asked for English strings, whatever the client's locale.
ns.L = {
  title = "Stockpile",
  newStockpile = "New stockpile",
  tabBuy = "Buy",
  tabSell = "Sell",

  invested = "Invested",
  sellsFor = "Sells for, at today's prices",
  profitNow = "Profit if sold now",
  nextStep = "Next step",
  kinds = "%d kinds of goods",
  afterCut = "%s reaches you after the 5%% cut",
  againstPaid = "after the cut, against what you paid",
  nothingToSellYet = "nothing to sell yet",
  noPrices = "no prices without TSM",

  stepHold = "Hold",
  stepSell = "Sell",
  stepBuy = "Buy",
  stepAdd = "Add goods",
  inDays = "in %d days",
  inOneDay = "in 1 day",
  today = "today",
  noteFirst = "first selling day %s, %s",
  noteSecond = "second selling day %s, %s",
  noteThird = "third selling day %s, %s",
  noteEnd = "all out by %s, %s",
  notePassed = "end date %s passed",

  plan = "|cffa8a8a8Selling plan:|r a third from %s, two thirds from %s, the rest from %s, all out by %s"
    .. "      |cffa8a8a8Early:|r up 50%% sells a third      |cffa8a8a8Stop:|r down 15%% and still falling sells all",

  colItem = "Item", colHeld = "Held", colTarget = "Target", colPaid = "Paid each", colPrice = "Price now",
  colToday = "Today", colBreakEven = "Break-even", colWorth = "Worth now", colProfit = "Profit",
  colPct = "%", colAction = "What to do",

  actHold = "Hold",
  actSell = "Sell %d",
  actFetch = "Fetch %d from the bank",
  actBuy = "Buy %d",
  actSetTarget = "Set a target",

  total = "Total",
  totalSell = "%d lines, paid %s",
  totalSellNoPrice = "%d lines, no prices",
  sellsForTotal = "sells for %s",
  totalBuy = "%d lines under target, %d to buy",
  costs = "costs %s",

  hintSell = "Click a line to buy or post it. Point at a line for the detail. Alt-click a Sell line: post all of it in your bags.",
  hintBuy = "Click a line to buy it. Click a target to change it. Point at a line for the detail. "
    .. "Shift-click an item link or drag an item in to track it. Right-click a line to stop tracking it.",
  checkPrices = "Check prices",
  postAction = "Post action",
  buyAction = "Buy action",
  nothingToSell = "Nothing to sell now",
  nothingToBuy = "Nothing to buy now",
  tsmNeeded = "TSM needed",

  tsmMissing = "|cffff4a4aTradeSkillMaster is not loaded.|r Stockpile reads counts on all your characters and auction "
    .. "prices from TSM. Enable TradeSkillMaster, then type /reload.",
  emptyTitle = "Nothing tracked yet",
  emptyText = "Shift-click an item link while this window is open, or drag an item from your bags onto it, to track it here.",

  tipBags = "In your bags", tipBank = "In your bank", tipHeld = "All characters", tipBase = "Stockpile peak",
  tipEarly = "Early rule: up 50% against what you paid", tipStop = "Stop rule: down 15% and still falling",

  badTitle = "Stockpile: type a name, then four dates YYYY-MM-DD in order "
    .. "(first, second and third selling day, end date), e.g. Raid opening, 2026-12-07 2026-12-10 2026-12-14 2026-12-16",
  openAH = "Stockpile: open the auction house first.",
  notInBags = "Stockpile: none in your bags; fetch it from the bank first.",
  noPrice = "Stockpile: no price for this item yet; click Check prices.",
  tryAgain = "Stockpile: item data is loading; click again.",
  useDefaultAH = "Stockpile: switch to the default auction house window to search this item.",
  posted = "Stockpile: posting %d x %s at %s each.",
  added = "Stockpile: now tracking %s.",
  removed = "Stockpile: stopped tracking %s.",
}
