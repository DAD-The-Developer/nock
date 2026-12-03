## Nock 3.14.0 (2026-12-02)

Pro gold tools for Wow Forever: Nock remembers Auction House prices, runs a live farm meter, and tells you what to post, vendor or keep.

### New

- Auction House price memory. Open the Auction House and press Scan prices (under its window), or turn on the optional auto-scan of your bag items and the items Nock tracks. Nock stores the lowest buyout and the median of your recent scans per item, with a timestamp, for your realm and faction. It works without Auctionator; with it, the fresher of the two prices is used. Prices over 7 days old are dropped. Scans are throttled and wait for Blizzard's own searches. /nock scan, /nock scan stop, /nock scan auto | all, /nock prices.
- Every value now uses it. Bag tooltips, the bag value on the dashboard and the Keep — worth selling tag read the same price memory, and say how old the auction price is.
- Farm meter. A compact movable panel (/nock gph, drag with /nock unlock) with live gold per hour from raw coin, plus the vendor value and the auction value (after the 5% cut) of what you loot as separate lines, and a total that counts each item once at its better price. Start, Pause, Resume, End and Reset. Time and gold are tracked per zone, or per subzone if you turn that on.
- Best spots. Every finished session adds its zones to a history. /nock gph best ranks your zones by gold per hour. Zones with less than 5 minutes are left out so a quick pass doesn't win.
- End-of-session summary: gold per hour, top loot, what to post on the Auction House and what to vendor, from what is still in your bags. A calm toast plus chat lines. /nock gph last shows it again.
- Sell advisor. Bag tooltips and small AH, V and K tags on bag slots say Auction House, Vendor or Keep. The Auction House value after the 5% cut and an estimated deposit has to beat the vendor price by a margin (15%, at least 50c) with a price under 3 days old. Trade goods and green or better gear with no fresh price say Keep. /nock sell ah | vendor | keep | clear <item>, /nock sell margin <percent>.
- Sell Vendor-marked button at merchants. One click sells the items marked Vendor and never anything else. Keep, quest items and soulbound gear above green are not sold unless you marked them yourself, and each slot is checked again right before it is sold. The grey junk seller is unchanged.

### Improved

- Forever's Auction House uses a different set of functions than older Classic. Nock reads the whole market in pages, one request at a time, and falls back to per-item searches if only the old functions exist.

