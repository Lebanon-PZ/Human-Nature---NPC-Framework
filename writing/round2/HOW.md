# Round 2 of the writing: how it is written

A draft. The game reads nothing in this folder. Five files, one per family: `help`, `deals`, `hard`, `telling`, `youthem`.

**Read `writing/round3/HOW.md` first, all of it.** The world, the tone, the eight voices, the form and the rules are the same. This page only adds what round 2 needs. For the voices at their best read `writing/round3/home.txt` and `writing/round3/people.txt`.

Check your own file as often as you like (they write nothing):

    /c/lua51/lua5.1 tools/talk.lua draft round2 help     your file by itself
    /c/lua51/lua5.1 tools/talk.lua draft all help        your file against all 13,000 lines there are

The second must say DRAFT OK in the end: no line of yours may stand anywhere else.

**The talkative voice does not shout.** One "!" in a line at most, and only in some lines. Chatty and tired, not cheerful. The others hardly ever use one.

These talks are mostly with people who are not friends: strangers, neighbors, somebody met twice. So mind who is speaking: wary, desperate, proud, sly, decent. A threat is quiet. A person who begs hates it.

## Facts

All of round 3's table and round 1's may be used, and these. Every one is really so in the game.

| Fact | True when |
| --- | --- |
| promise.open, promise.due, promise.late | you promised them something ({owed}); it is due today; it is overdue |
| promise.kept, promise.broken | you kept your last promise to them; you broke one |
| they.promised, they.owe, you.owe | they promised you something; they owe you a good turn; you owe them one |
| you.have.food, you.have.water, you.have.care, you.have.weapon | it is in your bags: food, water, bandages or pills, a spare weapon |
| they.have.food, they.have.water, they.have.care, they.have.rounds | the same, in theirs |
| they.asked.help, helped.before, refused.before | they asked you for something and it is open; you helped them before; you turned them down before |
| gives.food none.food short.food (and water, care) | built: asked for it, they would give; have none; have too little |
| they.needit | they really need what you hold out |
| deal.open, deal.first | a swap lies between you: {yours} for {theirs}; you never swapped before |
| deal.fair, deal.short, deal.rich | what you offer: about right; too little; more than it is worth |
| deal.good.before, deal.bad.before | a swap with you went well; went sour |
| you.stole, you.stole.seen | you took {stolen} from them and they know; they saw you do it |
| they.stole | they took {stolen} from you |
| lie.caught | something you told them of yourself was not so, and they found out |
| you.struck, they.struck | you hit them; they hit you, on another day |
| you.threatened, they.warned | you threatened them before; they have warned you off already |
| you.robbing, they.robbing | right now one of you is taking from the other under threat |
| they.stronger, you.stronger | how a fight would go, as they judge it |
| gun.on.them, gun.on.you | a gun is pointed, right now |
| they.sorry, you.sorry.before, made.up | they feel bad for what they did to you; you said sorry before; it was settled |
| you.know.dead, you.know.water, you.know.food, you.know.bed | you know where: {deadway} for the dead, {place} for the rest ("north-east") |
| they.knew | they knew it already |
| news.true, news.false | what you told them last time turned out true; turned out false |
| told.alone, told.family, told.job | you told them you're alone; that you had a family; what your work was |
| treated.them, treated.you, gift.them, gift.you | you bound their wound; they bound yours; you gave them {gift}; they gave you {gift} |
| you.ignored | they spoke to you and you walked off |

Slots of round 2: {theirs} {yours} (things in a swap) {owed} {gift} {stolen} (a thing, as the game names it: "Canned Corn") {deadway} {place} (a direction). Items are written with capitals and without an article: "That {stolen} was mine." reads well, "a {stolen}" often does not.

Effects of round 2: `promise food|water|care|back` (you will bring it, by tomorrow), `open give|medical|trade` (built: opens the panel beside the talk), `hand food|water|care` (built: they hand it over), `tend` (built: they bind your wound), `ask food|water|care|bed` , `swap` (the deal is done), `better` (you put something on top), `demand food|water|weapon|leave`, `threaten`, `yield food|water|weapon` (they hand it over in fear), `backoff` (you let it go), `lower` (you lower your weapon), `sorry`, `tell dead|water|food|bed` (they know of it from then on, and find out whether it was true), `vouch other|friend`, `smear other|rival`, `about alone|family|job|killed|lost`. And kind, slight as before.

A lie is a pick with the word lie before the colon.
