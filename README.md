# Pugger Waylaid Companion

A World of Warcraft Classic addon for the two trade factions, Durotar Supply and Logistics and the Azeroth Commerce Authority. It lists every Craftsman's Writ and Waylaid Crate, where each is turned in, and which you have handed in. Since the hotfix of 8 December 2026 the writs are one-time quests (they were dailies), each worth 175, 225 or 300 rep by tier.

## Pages

Open the window with `/pwc`, the minimap button or the addon compartment.

- **Overview**: your standing; **Completion**, how many writs of each tier you have handed in and the rep the open ones are worth; **Cost**, roughly what the next standing costs at AH prices in the writs you haven't handed in, cheapest per rep first (marked *not enough* when all of them fall short), what every open writ costs, and in Forged Delivery Receipts (15 Merchant's Favor for 50 rep each) with the favor from the crate whose favor costs least; and the turn-ins to the next standing and to Exalted (orange when the tier has fewer writs open).
- **Craftsman's Writs**: every writ for your side, grouped by tier, by profession or in one list: material, rep, cost (per 100 rep by default), available, zone of the turn-in, status. The writs you have handed in show **Done** and go to the bottom of their group, whichever column you sort by. Each turn-in gives a Coin Pouch (the same name for every tier), and its average silver comes off the cost: Journeyman 70s (40s to 1g), Expert 1g 87s (1g 25s to 2g 50s), Artisan 4g 50s (3g to 6g). The highs are the hotfix's; the rest is the earlier pouches scaled up and not yet seen in game. The Cost button's **To buy** leaves it out. A cost below 0 (a green minus) means the pouch pays more than the writ and its material. Click a row: map (or, at the auction house, buy).
- **Waylaid Crates**: every crate, grouped by tier, by profession or in one list: the Merchant's Favor it pays, its cost with its cheapest material (per favor by default), available. Each material under a crate shows the crate's cost filled with that one, and the cheapest is ticked. Crates of gathered goods (herbs, ore, textiles, curiosities) are white, crates of crafted goods (ingots, fabrics, parts) green, and a green crate pays twice the favor of a white one of its tier. A turn-in also pays half its favor in silver (5 favor, 2s 50c); that comes off the cost, except with the Cost button's **To buy**. A cost below 0 (a green minus) means the silver pays more than the crate and its material. At the auction house, click a crate's row to buy it.
- **Fastcraft**: the crates in your bags, the materials in your bags that fill them, and how many crates that fills. **Craft** fills them all, one kind after the other (below).
- **Turn-ins**: every turn-in, by continent and zone, by name, cheapest first or most reputation still open first within each continent, with what each recipient's and each zone's open writs cost (writ and material, per 100 rep or absolute), and the reputation each zone's give. Writs you have handed in, and NPCs and zones with nothing left open, go to the bottom. Hover a zone for how its cost is made up: the writs, their materials, the full cost of buying both, the coin pouches' average silver back, and what is left, in all and per 100 rep. Also marked on the world map. Click a writ recipient: map (or, at the auction house, buy their writs). At the auction house, click a zone to buy the writs of everyone in it. Each zone lists its writs, each with the NPC that takes it; under Options, **Turn-ins: List** can list the NPCs instead. Click the X at the end of a writ's row to leave that writ out (or of an NPC's row, all its writs): it no longer counts in the zone's cost, and buying the zone or adding it to the wishlist skips it. Click the X again to count it back. Each character keeps its own.
  - Hover a marker on the world map for its writs: **Done**, **Ready** with a tick (writ and material in your bags), **Writ** and **Material** with a tick or a cross when your bags have only one of the two, or **Open**. When what your bags lack (the writ, or its material) is elsewhere on the account (bank, mail, another character), it shows underneath who has the writ and the material and where.
- **Wishlist**: writs, crates and materials you want on one character, and how many that character has in its bags, bank and mailbox (below).
- **Rewards**: what your faction's quartermasters sell, one list per profession, each with its own quartermaster, by standing, with its cost and whether you can buy it; a recipe the character already knows shows a tick and **Learned** (from the recipe's tooltip, or from the character's profession window: open it once on each character so its recipes are noted). The lists fill in the first time you open each quartermaster's shop. At the bottom, **Merchant's Favor still needed**: for each of the character's professions, the favor for the recipes it has the skill for and hasn't learned (click a profession to list them, and right-click a recipe there to ignore it: it moves to the bottom of the list and isn't counted until you right-click it again); the certifications of its professions it doesn't have; and the Pack Kodo. Right-click the certifications or the Kodo to ignore them the same way.
- **Transfer**: mail, bank and buying for writs (below).
- **Options**, at the foot of the menu: how **Scan AH** scans (**Full AH** or **Item by item**), and whether a scan item by item counts what's available after, for the cheapest 10, 25 or 50 writs and crates or all; the scale (per 1, 10, 100 or 1000 rep or favor, each on its own); item names by tier colour or in their in-game rarity colour (the tier then shows in the Profession column's colour, or in the Tier column when sorted by profession); the world map markers' size (25% to 200%, with a preview), whether they show, and whether they grow as the map zooms in; whether the Turn-ins page lists NPCs or writs; whether the wishlist takes a right-click or a shift-right-click; which lines the writ and crate tooltips get, or none; **Show both names**; and the window's **Style**, Modern (flat and dark) or Classic (the game's own frames), which changes after a reload; and **What's new**, the list of what changed in this version (it also opens by itself the first time you log in with a new version).

A writ's or crate's own tooltip, wherever the game shows it (bags, auction house, mail, chat links), adds its tier and the reputation or favor it gives; for a writ, the profession and skill, the material it needs and its cost, and the turn-in zone with the NPC and coordinates; for a crate, each material that fills it with its cost (the cheapest in green) and your side's camp.

The world map markers also show on [OpenMap](https://www.curseforge.com/wow/addons/openmap)'s map, sized with its zoom and its own icon size.

The writs, crates, turn-ins, wishlist and rewards pages have a **Search** box beside their sort buttons: type part of a name (a writ, crate, material, profession, recipient, zone, quartermaster or reward) to keep only what matches. Click a group header to fold it. On the writs, crates and turn-ins pages, the **Cost** button at the bottom right switches between the cost per rep (or favor) and the absolute cost. Shift-click an item to link it in chat.

The addon also notes what each character spends at the auction house on writs, crates and their materials, for a later version to show. It stays in your saved variables and is not part of `/pwc export`.

## Prices

Prices come from the addon's own auction house scan and from [Auctionator](https://www.curseforge.com/wow/addons/auctionator), whichever saw the item more recently. Where neither has a price, or only one 3 or more days old, [TradeSkillMaster](https://www.curseforge.com/wow/addons/tradeskill-master)'s is used: its lowest buyout from its AuctionDB data, else its market value. TSM doesn't say how old its data is, so those prices carry no age. A recent scan of your own that found nothing listed is kept over TSM. Auctionator and TSM are optional: without them, the scan alone fills in every price.

On any list, click a column's heading to sort by it: once up, again down, a third time back to the page's own order. Each group is sorted on its own, and a crate's materials stay under it. By cost, either way, a cost missing a price (`+ ?`) goes after the whole ones, and no price at all last. The buttons at the top of the writs and crates pages group the list: by tier, by profession, or in one list. Drag a heading onto another to move the column there; each page remembers its order, and **Reset order** under Options puts them back. The arrow at the right of the headings opens the page's columns: click one to show or hide it (the first column always shows). Each page keeps its own choice, and the Turn-ins page one per view. The writs and crates pages start with their **Profession** and **Owned** columns hidden; with Profession hidden, a crate material's count in your bags shows after its name. The writs page shows the reputation at the end of the row.

To scan, open the auction house, then press **Scan AH** under a list. When the game allows it, the scan downloads the whole auction house in one go instead of searching: one answer prices every writ, crate and material on both lists, and counts how many of each are listed. The game allows a download once every 15 minutes, and the bar says how long until the next one. A download asked for by Auctionator's or TSM's full scan is read too, as it comes. A download can leave out a few items that are listed, so the scan searches for whatever it didn't price, and counts those it finds; if no download comes within 30 seconds, it searches as below. While it waits, the bar fills and counts the seconds. Under Options, **AH scans: Item by item** never downloads, and always searches as below.

Between downloads, the scan searches instead. Under the writs list (and the turn-ins, which share it) it searches every writ and every material a writ asks for; under the crates list every crate and what fills it. It searches for words several items share ("Leather" finds every leather at once), and only items no shared word catches get a search of their own, with a progress bar beside the button. `/pwc scan` searches both lists' items. Ticking **Quick scan** beside the button (off by default) makes a scan between downloads search only the 30 cheapest writs and their material, and each crate with its 2 cheapest materials. It's faster, but it can miss big price changes in everything else within those 15 minutes, and it doesn't count as the list's **Last scan**. Closing the auction house stops the scan and keeps what it found. Prices are kept per side (Alliance or Horde), whichever realm layer you are on. Each bar's **Last scan** is when a scan of its own list last ran to the end; a scan of the other list doesn't count, though the two share materials.

The download counts how many of each writ, crate and material are listed at or near the lowest price (within 10%). The **Available** column then shows how many sets, a writ or crate with its material, you can buy at the scanned price: the writs or crates at that price, or the sets their material at its price fills, whichever is fewer. A scan item by item counts nothing, so the column keeps the last download's counts (never more than are listed now), unless **Count what's available** is ticked under Options: then it searches the cheapest writs and crates (10, 25, 50 or all, as chosen there) and their material once more, cheapest first, to count them. Buying updates the counts too.

In the Cost / 100 rep column:

- `+ ?` means the writ or its material has no price, so the figure is only part of the cost.
- `*` means a price it is built on was last seen three or more days ago.

The **Cost** button at the bottom right of the writs and crates pages switches the column, a click at a time, between per 100 rep (or per favor), **Absolute** (one writ or filled crate, less the coin pouch or quest reward silver), and **To buy** (what buying the writ and its material, or the crate and a material, costs right now).

## Turn-ins the addon does not know yet

The shipped data has the turn-in for 139 of the 150 writs: what players recorded in game, checked against the quest finishers in [Questie](https://www.curseforge.com/wow/addons/questie)'s WoW Forever database and on Wowhead's WoW Forever pages. The addon learns the rest as you play: it reads the map point when a writ's quest is in your log, and notes who took the writ when you hand it in. What it learns is kept per account in `PuggerWaylaidCompanionDB`.

## Sharing what you've learned

Type `/pwc export` to get a string of what the addon has learned on your account: the turn-ins, the writs the data wrongly limits to one side, and what each quartermaster sells. It holds nothing about your characters, bags, mail or gold. Press Ctrl+C to copy it, then post it as an issue on the [addon's GitHub page](https://github.com/pbieber/waylaidcompanion/issues) (attach it as a .txt file if it is long), and it goes into the next release for everyone. You can also give it to another player directly.

To add a string someone shared, type `/pwc import`, paste it with Ctrl+V and press **Import**. Only what your account doesn't know yet is added: a turn-in you or the addon already know stays, and a quartermaster's list is replaced only by a newer one. Importing the same string twice changes nothing.

## Buying at the auction house

With the auction house open, click a writ's or a crate's row, or a writ recipient or a zone on the Turn-ins page. The buy window shows each item under **Paying** *price* **for:**. Nothing is bought without a click. If a scan is running, a popup asks whether to stop it and buy.

1. **Writ or crate.** Type an amount, or **Max** for all listed. Cheapest first; one click per writ. It shows how many are listed and how many of those at the scanned price, then how much of the material is listed at the scanned price and how many writs or crates that fills.
2. **Material.** Your writs or crates (in bags plus bought) times what each asks for, minus what your bags hold. For a crate it's the crate's cheapest material, and crates that other materials in your bags already fill need none.

A writ recipient: one of each of their writs that you haven't handed in and don't hold, then the material for those and the ones in your bags, minus what your bags hold. Material for a writ you skip isn't bought. A zone: the same for every recipient in it, their material bought together.

Material sold in bulk: **Buy** gets the exact price, **Confirm** pays. **Skip** moves on, **Cancel** stops.

Prices more than 3 minutes old are searched again first: when an item was last scanned longer ago, and when you click **Buy** on an offer that has sat that long (it then shows the new price, and what it was). The lowest price each search finds replaces the item's price on the writs and crates pages.

Buying every one listed at the cheapest price moves the price on the pages up to the next listing. Chat then says so: "Writ: Ebon Shiv now 52s, was 40s: you bought every one listed at 40s." When the window is done, chat says what you paid in all and, for a writ or crate, what one cost on average with its material.

## Filling crates

On the crates page, click a material under a crate. The window says how many of the crates in your bags it fills. **Fill a crate** uses a crate and picks the material for you, which starts the cast; click again after each cast, one click per crate. Not in combat.

To fill every crate in your bags, open **Fastcraft** and click **Craft**. The same window opens on the first crate your bags can fill; when that kind is done it moves on to the next by itself, until nothing is left to fill. It is still one click per crate. Click a crate in **Fastcraft** to start from that one: it fills down the list, then goes back to the top for the crates above it. Where a crate's first material runs short, the next one in your bags fills the rest.

For a crafted material (a bar, a bolt, a cured hide, an engineering part) the window also lists the recipes that make enough of it for the crates in your bags, what it is made of first; set **Craft for crates** to craft for more or fewer. Nothing is crafted without a click.

1. Open the profession. The addon reads its recipes while its window is open, and keeps them until you log out.
2. Click **Craft**. One click crafts one recipe as often as your bags allow; the queue moves on as the bags fill.

A recipe of another profession (bars for engineering parts) shows `open` and its profession: open that one to craft it. `Missing` is what the bags lack and no recipe you know makes.

## Transfer

A *set* is one writ and its material.

- **Mail**: one set of each writ in your bags to a character, up to 12 attachments a mail; click **Send** for each. Needs a mailbox open; it switches to the Send Mail tab. Your alts are listed once you have logged in on them (mail goes to first name and surname). Type any other name to send to it, or **Save** it as a button.
  - **Zone** picks which writs go: **All zones**, or only the writs handed in in one zone (each with the sets your bags hold for it). Writs with no known turn-in are under **Turn-in unknown**.
  - **Mail: Crates** sends every unfilled crate in your bags instead, each kind with the material in your bags to fill it: its cheapest material first by the last AH prices, then the next where that runs short. A crate with no material in your bags goes on its own.
- **Bank**: needs the bank open. **Bank to bags** and **Bags to bank**, each with:
  - **1 of each**: a writ of each kind and its material (into the bags: only kinds the bags lack).
  - **Extra**: every writ but one of each kind.
  - **All writs**: every writ.
- **Buying**: needs the auction house open. **Buy missing material** buys what the writs in your bags still need.

## Wishlist

Right-click to add to the wishlist:

- a writ: the writ and its material;
- a crate: the crate and its cheapest material (by the last AH prices);
- a material under a crate: the crate and that material;
- a writ recipient or a zone on the Turn-ins page: every writ handed in there and its material.

The row flashes green when it is added. Right-click again to add as much again. Under Options, **Wishlist: Add with** can make it a shift-right-click instead, for adding and for taking off. The Wishlist page lists writs, crates and materials, each with how many you want and how many the chosen character has in its bags, bank and mailbox, and how many are still missing: **Ready** once the bags and bank hold enough, **Mailbox** in yellow when enough is there only with what is waiting in the mailbox, and **Done** once that character has handed in the writ (its material with it). Another character's turn-ins count as they were when you last played it. Done rows are left out of buying, mailing and the glow. Pick the character at the top right; it stays chosen until you pick another. The character you are playing counts its bags now; another counts as it was when you last played it, and its mailbox as it was when last open there. Right-click a row to take one off: a writ with its material, a crate with one crate's worth of its material, or one of a material on its own. The **Search** box keeps the rows whose names match.

At the foot of the page:

- **Buy missing**, at the auction house: buys what the chosen character still lacks, less what the character you are playing holds in its bags.
- **Mail available**, at a mailbox, while another character is chosen: mails it what your bags hold of what it still lacks, a click on **Send** per mail.
- **Clear** empties the wishlist. The first click asks (**Click again to clear**); a second click within three seconds clears it.
- At the right, what the wishlist is worth handed in: the reputation of its writs and the Merchant's Favor of its crates (**+ ?** when a crate's favor isn't known yet).

While another character is the target, what it still lacks glows green in your bags, bank and mailbox (the game's own windows, not bag addons or TradeSkillMaster's mail window), so you can mail it over; untick **Glow in bags, bank and mail** under Options to turn that off. Hold **Alt**: your bags glow the writs handed in in the zone you are in, and an open mailbox everything on the wishlist, whoever it is for. Writs your character has already handed in are tinted red in the same bags, bank and mailbox, so the ones it can no longer use stand out.

## Writs on other characters

The Owned column (show it with the arrow at the right of the headings) counts the writs on every character of the account: bags, bank and mailbox. Another character counts as it was when you last played it, the bank as it was when last open there. A number on its own is on the character you are playing; a writ on another character shows that character's name. Tick **Show both names** under Options, or type `/pwc names`, to show first name and surname. The crates page counts crates the same way. The tooltip lists every character and where they keep them, for the writ and for its material.

## Commands

| Command | What it does |
| --- | --- |
| `/pwc` or `/waylaid` | Show or hide the window |
| `/pwc writs`, `/pwc crates`, `/pwc fastcraft`, `/pwc turnins`, `/pwc rewards`, `/pwc transfer`, `/pwc options` | Open the window on that page |
| `/pwc map` | Show or hide the world map markers |
| `/pwc minimap` | Show or hide the minimap button |
| `/pwc scan` | Start or stop the auction house scan of writs and crates (`/pwc scan writs`, `/pwc scan crates`: one) |
| `/pwc names` | Show first name only, or first name and surname |
| `/pwc where` | Print what the game reports for each writ in the quest log |
| `/pwc export` | Show a string of what the addon has learned, to share |
| `/pwc import` | Add what a shared string knows |
| `/pwc shop` | At an open shop, print what the Rewards page reads from it |

## Install

The addon's files are at the root of this repository, so the folder has to be named after the addon:

1. Download or clone this repository.
2. Put it in `World of Warcraft/<client>/Interface/AddOns/` as a folder named `PuggerWaylaidCompanion`.
3. Restart the game. After an update `/reload` is enough, unless the update adds a file.

## Scripts

Both need Python; the first also needs `lupa` (`pip install lupa`).

- `python scripts/bake_waylaid.py` reads each account's saved `PuggerWaylaidCompanion.lua` (read-only) and the strings players shared, and writes the turn-ins, writs for both sides and quartermasters' rewards into `Data/Recorded.lua`. Save shared strings as `.txt` files in `shares/` (several per file and line breaks are fine), or name files on the command line. `--dry-run` reports without writing; `--no-saved` leaves out this computer's saved data; `--wow` sets the game's folder.
- `python scripts/release.py` builds `dist/PuggerWaylaidCompanion-<version>.zip`, the file to upload to CurseForge. Give it a version, as in `python scripts/release.py 0.4.0`, to write that into the toc first.

## License

MIT. See [LICENSE.txt](LICENSE.txt).
