# True Open All

A small WoW Forever addon that makes the mailbox's **Open All** button keep going until the mailbox is really empty.

The game's own button makes one pass over the loaded mail (100 at most), and one mail error makes it skip every other stack of that item. This addon replaces what the button does:

- Retries mail errors, and skips an item only after three errors in a row.
- Waits for the server to send the rest of your mail, with a countdown on the button. Leave the mailbox open.
- Click the button again to stop.
- With full bags, it still collects gold, then tells you items were left behind.
- Leaves cash on delivery (COD) and GM mail for you to open yourself, as the game does.

It also adds a **Take** button to an opened mail, left of Reply, which takes all the gold and items in that one mail. It's greyed out for COD mail, mail with nothing to take, and while Open All is running.

## Install

Copy the `TrueOpenAll` folder into `World of Warcraft/_forever_/Interface/AddOns`, then restart the game.
