<p align="center"><img src=".github/logo.png" width="160" alt="Quinta's Raid Consumables logo"></p>

# Quinta's Raid Consumables

Works out how many consumables you need for your raid and keeps track of what you have. Made for WoW Forever.

**Raid time:** set how long you raid and it calculates how many of each buff you need to keep it up the whole time, based on each buff's duration. Durations are updated when you use the item, so the numbers stay accurate. Items without a duration, like potions, use the amount you set yourself.

It counts what's in your bags and bank and shows what's missing. It comes with a list of the usual raid consumables (flasks, elixirs, potions, protection potions, food, weapon oils and stones, Zanza, jujus, engineering items and paladin reagents), and you can add other items by name or item ID.

At the bank there are buttons to move what you need into your bags or back into the bank. It checks for free bag space first and skips the reagent bag.

At the auction house there's a Consumables button next to the close button. You can buy everything that's missing at once or one item at a time. If Auctionator is installed it shows prices, can make a shopping list with the missing amounts, and buys right away when the price is close to Auctionator's. If the price is higher, it asks you to confirm first. This can be turned off in the settings.

If you use EllesmereUI, there's an option to match its look.

## Commands

- `/qrc` opens and closes the window
- `/qrc settings` opens the settings

Auctionator and EllesmereUI are optional.

## Install

Install it with the CurseForge app, or download this repository and put the files in `Interface\AddOns\QuintasRaidConsumables`. The folder has to have exactly that name.

## Planned

- Items with charges (like weapon oils) counting each charge as one use. Not working correctly yet.
- A window to use your potions and buffs from your bags, which tracks how long each one has left during the raid so you know when to refresh it.

## License

GPL-3.0, see [LICENSE](LICENSE).
