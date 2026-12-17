<p align="center"><img src=".github/logo.png" width="160" alt="Quinta's Raid Consumables logo"></p>

# Quinta's Raid Consumables

Works out how many consumables you need for your raid and keeps track of what you have. Made for WoW Forever.

## Features

- Set how long you raid and it works out how many of each consumable you need, from how long each buff lasts
- Counts what's in your bags, bank and mailbox and shows what's missing
- Comes with a list of raid consumables you can get in Forever, and you can add your own by name or item ID
- Warns you when two things on your list don't stack
- Buff bar: one click to use each consumable you carry, with a timer. Buttons hide while the buff is on you and come back when it's about to run out
- Bank: take out what the raid needs, only the surplus, or everything, and put it all back in one click
- Auction house: buy everything missing or one item at a time, with Auctionator prices. It never buys the same thing twice
- Crafting: the mats and what they cost under each craftable item, a Buy mats button, and green names for what you can craft
- Jujus: what each turn-in takes and what its mats cost, and ticking one adds its mats to your list
- Classic look by default, or EllesmereUI's look if you use it

---

**Raid time:** set how long you raid and it calculates how many of each buff you need to keep it up the whole time, based on each buff's duration. Durations are updated when you use the item, so the numbers stay accurate. The Lasts column shows every duration, short ones too. Buffs under 10 minutes (like Mighty Rage Potion) and items with no duration (like healing potions) use the amount you set yourself. Food counts the Gourmand legacy talent (33/67/100% longer Well Fed). It's per character: it looks for your rank at login and when you eat food from the list, or you can set it in the settings.

It counts what's in your bags, bank and mailbox and shows what's missing. It comes with a list of raid consumables you can actually get in Forever (flasks, elixirs, potions, protection potions, food, weapon buffs, jujus, juju mats and explosives, including Forever's new ones and a few for one class only, like rogue poisons), and you can add other items by name or item ID. A new character's list starts empty, apart from the reagents its class uses. Juju mats show which quest they're for and what it gives. Each juju shows what one turn-in takes and what the mats cost at the AH, and ticking one adds its mats to your list. Engineering items you can't use (most need Engineering) aren't offered, and the EZ-Thro ones work for everyone. Soulbound items are never bought. If two things on your list cancel each other out (two flasks, two foods, two crit elixirs, or an elixir whose stat something else already gives more of), they get an orange ! and the tooltip says why. Items with charges, like some weapon oils, count each charge as one use.

**Buff bar:** a row of buttons for everything ticked on your list that you carry, potions and short buffs included. Click one to use the item (weapon oils and stones: left-click for your main hand, right-click for your off hand). Each button shows how long the buff has left. The timer turns gold under 5 minutes, so you can see what needs refreshing during the raid. The buttons are grouped by category (flasks, elixirs, food, weapon buffs and so on), each category on its own row. A button hides while its buff is on you and comes back when there are 3 minutes or less left (you can change the time or turn this off). It has its own settings page where you choose buttons per row, number of rows, spacing, size, opacity, icon zoom, layer, font, outline and text sizes, and whether it shows a title bar and background. You can also unlock it to drag it anywhere, and it locks itself when combat starts. Unlocked, Match width and Match height size it to another part of your screen, like an action bar, and it keeps that size when items come and go. You can set it to show only inside raids.

**Bank:** you can take out what your raid time needs, take out only the surplus (what's over that need), take out everything on your list, or put it all back in the bank. Take for raid and Take surplus leave unticked items in the bank. Take for raid and Take surplus need Raid time on. It checks for free bag space first and skips the reagent bag. There's a Consumables button on the bank window too (Blizzard's or EllesmereUI's) that opens and closes the window next to the bank. Your chat shows what it took out or put back (only you see it).

**Auction house:** there's a Consumables button next to the close button. You can buy everything that's missing at once or one item at a time. If Auctionator is installed it shows prices, can make a shopping list with the missing amounts, and buys right away when the price is close to Auctionator's. If the price is higher, it asks you to confirm first. This can be turned off in the settings. Everything you buy goes to your mailbox, so the addon reads the "You won an auction" line in chat and counts it under Mail. That way it never offers to buy the same thing twice, and it won't start another purchase until the last one has gone through.

**Crafting:** craftable items get a second line with what one craft takes, what the mats for one cost next to the item's own price (green when crafting is cheaper), and what the mats for the missing ones still cost. At the auction house a Buy mats button on that line buys them, minus what you already have in your bags, bank and mail. Vials are left out, since vendors sell them. Items you can craft show their name in green: open each of your profession windows once so the addon can see which recipes you know.

It uses the classic WoW look by default. If you use EllesmereUI, there's an option to match its look instead.

## Commands

- `/qrc` opens and closes the window
- `/qrc buffs` shows or hides the buff bar
- `/qrc unlock` and `/qrc lock` let you move the buff bar
- `/qrc settings` (or the gear on the window) opens the settings

Auctionator and EllesmereUI are optional.

## Install

Install it with the CurseForge app, or download this repository and put the files in `Interface\AddOns\QuintasRaidConsumables`. The folder has to have exactly that name.

## License

GPL-3.0, see [LICENSE](LICENSE).
