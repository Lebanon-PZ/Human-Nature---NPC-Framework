# Prices: what a thing is worth, to whom, and when

Written 2026-12-25, from Joe's order of that day: "Do items have a supply and demand value to them based on the groups so trades are never the same?" and "Build all three". It carries out what he asked on 2026-12-24: "items will be weighted so trades are more fair. And then depending on the survivors/groups needs, the trade prices change".

## What it was

Two rules, in two units. A person (`HN_Trade.weigh`) went by need, 0 to 1; anything that met no need was worth the same as any other of its sort (every spare weapon 0.25). A group (`HN_Barter.worth`) went by amount times shortage. Two faults of both, found while reading: a friend gives more than he gets on every swap, without end, so the same two things could go back and forth for gain; and a thing a group had asked for was bought at full price and sold back cheap.

## One rule

`HN_Value`: what a thing is, and what the world does to its price. `HN_Price`: what it is worth to one side. One unit: what keeps one person for a day is about 1.

1. **The thing itself.** From the game's own numbers for it, so things from mods have a value too: a weapon by its damage, crits, reach and how long it lasts; food by what it fills and how long it keeps; clothes by warmth and protection; a bag by what it takes and how light it makes it; rounds, boxes of rounds by what is in them; the rest by its sort. How rare it is in the loot tables moves it a little. A short list by hand for what no number says (antibiotics, a generator). Then its state: worn, half used, no longer fresh.
2. **The world**, once a game day: how much loot the settings leave and how much of it is gone by now; what nobody makes any more (rounds, medicine, tins); power and water off; the cold season, coming and there. All of it slowly.
3. **Who they are**, once a game hour: from the skills of all who belong to it, beds sown, zombies killed, guns carried. Never a label. Somebody who learns, dies or moves out changes it.
4. **What they have**: the first is worth most, each more of it less. Need goes over all: at the worst it lifts a price by more than thirty times against a full store.

## Why it cannot be milked

What a side holds has one worth (a sum over what it has). What it gains by getting a thing is how much that sum goes up, what it loses by giving one how much it goes down. So there and back again is zero, whatever the way round, and a stranger wants a quarter on top each time. Friends and people who are afraid may go under even, but only so much, and that comes back slowly. Between two groups there is something to earn as long as they differ; each trip makes them differ less.

## Where it goes

Into the three places by their own doors: the swap panel (`Trade.weigh`), groups far away and people you send from the trade stall (`Barter.worth`, `Barter.offer`). If it fails, the old rule goes on by itself. Why something is dear or cheap is said in the panel, and can be asked.

## Call rate

Nothing runs by itself. A type of thing is read once a session; the world once a game day; who they are once a game hour, for a side that is asked about; the sum over what a side holds on a click in the panel, or once for a swap at a door.
