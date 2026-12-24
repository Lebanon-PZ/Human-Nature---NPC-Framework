# Round 3 of the writing: how it is written

A draft. The game reads nothing in this folder. Five files, one per family: `together`, `home`, `before`, `feelings`, `people`. The reading page comes before any of it ships.

Check your own file as often as you like (from the HumanNature folder; it writes nothing):

    /c/lua51/lua5.1 tools/talk.lua draft round3 home

Read first: `writing/round1/now.txt`, `writing/round1/light.txt` and `writing/round1/said.txt`. They set the form and the eight voices. Match them. Then `dialogue-plan.md` sections 5 to 7.

## The world and the tone

A quiet, grey survival story in Knox County, Kentucky, July 1993 and after: small towns, highways, farms, empty kitchens. The Walking Dead's early seasons, not a comic. People talk short. Six words is normal, fifteen is long. Dry, a little dark, and sometimes kind when you don't expect it. Nobody explains themselves. Nobody makes speeches, and nobody sounds like a quest giver or a therapist. People dodge, change the subject, say half of it. Concrete things beat feelings: a porch light, a dog's bowl, a shift at the plant.

The dead are "the dead", "them", "those things". Never "zombies", "walkers", "infected". No swearing past "hell" and "damn". Never sexual violence, never torture or gore, no children (nobody lost a child, nobody mentions one), no real people or brands, no slurs, nothing after 1993, no hint that this is a game. No suicide: despair is "I don't know what for", never a wish to die.

They/them for anybody whose name or place in the world is filled in: nobody knows if {friend} is a man or a woman.

## The eight voices

| Voice | |
| --- | --- |
| terse | Says it once, in a short whole sentence, and is done. Never a riddle: whoever hears only the question and this line understands it (Joe, 2026-12-24: the first draft "makes no sense") |
| warm | Fusses over you. "Honey", "dear", now and then, not in every line |
| dry | Jokes with a straight face |
| nervous | Doubts everything, starts again, checks with you |
| blunt | Rude and means it. Honest to a fault |
| careful | Weighs each word. Polite, keeps a distance |
| talkative | Wanders. Gives you more than you asked |
| cold | Flat. Formal. Gives nothing away |

A line must be somebody's: swap two voices and it should sound wrong. A warm person is still warm when they refuse you. A cold one can love you: it shows in what they do for you, not in the words.

## The form

    family home

    thread share
      ask   Are we splitting the food fair?     <- what YOU say to open it
      when  housemate and not they.fear.you     <- facts; and, or, not
      press 14                                  <- how much it presses; more lines may add
      press 20 if home.foodlow
      again 3 days                              <- hours, days, always
      step start
        do   kind                               <- an effect, when they say this
        they low if home.foodlow                <- the first true one is said; the LAST needs no fact
        they fine
        pick more if home.foodlow : I'll go out for some.
        pick push do slight : You eat more than me.
      step more
        they thanks
      step push
        they said.stung                         <- a thought of round1/said.txt

    words low
      terse     Running low. / Not much left.
      warm      ...

- Every thought you name needs **all eight voices, at least two wordings each**, and three where it will be heard often. Two wordings on one line are parted by " / ".
- A line is at most 75 letters. A slot counts as 14. No wording twice anywhere (over 16 letters), not even across files: so no stock phrases.
- Words belong to your family by themselves (`words low` in home.txt is home.low). From round 1's `said` you may use: open, again, bye, notnow, wont, danger, left, greet, thanks, thanked, stung, luck, askless, notell. Do not write to `said`.
- A thread is two to five steps deep. Two to four picks: often the kind one, the plain one, the hard one; sometimes things that are really different. A pick is what a player would want to say: short, plain, no jokes that put words in their mouth. A few threads should go on into another: `pick family.thread/step : ...` (inside your own file only), or `pick family.thread/ : ...`.
- They ask things back. Some threads are opened by them: `raise <facts>` instead of `ask` (no opening line of yours).
- `do kind` for a kind word, `do slight` for a hurtful one, on the pick or the step it belongs to. Not on every pick.
- No numbers, ever, about what they think of you. It shows in what they say.
- Put a one-line comment (`# ...`) over a thread where what makes it true is not plain.

## Facts you may use

Built already: they.hungry they.thirsty they.tired they.hurt they.ok they.armed they.alone they.home (has one) they.here.home (is in it) they.trust they.wary you.armed name.known first.meeting dead.near doing.water doing.food doing.supplies doing.home doing.findhome doing.bed doing.nothing raining snowing foggy cold hot indoors they.grudge you.hurt you.bleeding you.hungry you.thirsty together (travels with you) waiting with.others housemate (lives with you) here.fits (this house would do) would.come would.stay for.love for.fear live.love live.fear.

Round 1's: they.ill they.bitten they.loaded they.gun just.fled night morning evening power.out met.often met.others seen.other know.water know.food know.bed.

Round 3's:

| Fact | True when |
| --- | --- |
| together.new, together.long | travelling with you under a day; more than a week |
| leads.you | you follow them, not they you |
| just.fought, just.fled, you.fled | a fight in the last hour; they ran; you ran and left them to it |
| you.saved.them, they.saved.you, you.hurt.them | it really happened |
| away.long | you have not met for over a week |
| home.new, home.long | living together under two days; over two weeks |
| home.many | three or more live there |
| home.yours | it was your house first |
| home.foodlow, home.foodfull, home.waterlow | the larder, really |
| home.unsafe | a broken door or window, or the dead at the walls lately |
| they.brought | they brought something in today |
| they.open, they.close | they care enough to talk of the past; enough for the thing they do not talk about |
| they.honest | an honest person. If not, they may shade it: write such lines so that they still work as a dodge |
| was.builder, was.care, was.law, was.army, was.fire, was.land, was.kitchen, was.thief, was.nothing, was.other | the work they really had: carpenter, mechanic, electrician and the like; nurse, doctor; police, guard; soldier; fire service; farm, forest, fishing; cook; burglar; no job; anything else |
| lost.partner, lost.parent, lost.sibling, lost.friend, lost.nobody | exactly one is true |
| got.woods, got.hid, got.people, got.alone, got.fought | how they got through the first weeks: exactly one |
| secret.left, secret.killed, secret.stole, secret.lied | the thing they do not talk about: left somebody behind; killed a living person; took from people who needed it; is not who they say. Exactly one |
| shaken, shaken.badly | the game's own panic and stress in them |
| killed.today, killed.person, saw.death | put down the dead today; killed a living person since you know them; saw somebody die lately |
| grief.fresh, grief.old | somebody they cared for died: days ago; weeks ago |
| feels.low, feels.good, feels.bored | the game's own unhappiness and boredom |
| they.brave, they.nervy, they.loner, they.fond, they.fear.you | who they are; what they feel for you |
| has.friend, has.rival, has.feared, has.gone | there is such a person, and the slot names them: {friend} {rival} {feared} {gone} (dead) |
| other.near | somebody else is right here: {other}. With other.liked, other.disliked, other.kin (lives or travels with them), other.killed, other.stole, other.helped (what they really know that person did), you.know.other |

Slots: {name} (their own full name) {weapon} {way} {homeway} and {job} (as the game names it: "Carpenter") {hometown} {lost} (a first name) {days} ("six days") {friend} {rival} {feared} {gone} {other} {housemate}. A line with a slot is only safe where the fact that fills it is true: {friend} only under has.friend, {lost} only where lost.nobody is not.

Effects: kind, slight, wait, resume, part, join, movein, evict, gap close, gap loose; and new: `about <word>` (what you told them of yourself is remembered: about alone, about family, about job, about killed, about lost), `vouch` and `smear` (you spoke well or ill of {other}, {friend}, {rival}: it counts a little with them, and can come back to you).

A lie is a pick with the word lie before the colon: `pick alone lie do about alone : I'm on my own.`
