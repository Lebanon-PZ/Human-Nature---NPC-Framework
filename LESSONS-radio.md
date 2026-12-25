# Lessons from the radio night (2026-12-25)

In a file of their own so the night's branches do not clash. They belong at the end of LESSONS.md.

## Radio 1. A message nobody has to answer

**What we built.** Survivors carry real walkies. You can call, and whoever has a set on that channel, switched on and in reach, hears it. Some answer. Some come. Some listen and say nothing.

**Nobody sends a message "to" anybody.** That was the whole trick. A thing said on the air is one small table: where it was said, on which channel, how far it reaches.

```lua
if rd.ch ~= m.ch or HN.dist2(o.x, o.y, m.x, m.y) > m.r * m.r then return nil end
```

Every survivor is asked that one question. So overhearing, being too far off, and the wrong person listening are not features somebody had to write. They are what is left when you do not write "to".

**A battery with no timer.** Nothing counts the battery down. We keep how full it was and when we looked, and work out the rest when somebody asks: `rd.p - (now - rd.at) * Radio.DRAIN * rd.u`. A hundred walkies cost nothing while nobody talks.

**Wrapping.** Reading an item already had one owner, the code for food and bottles. We keep the old function in a local and call it for everything that is not a radio:

```lua
local read = Carry.readHook
Carry.readHook = function(item, e) if instanceof(item, "Radio") then ... return end if read ~= nil then return read(item, e) end end
```

**What went wrong.**
- Whoever misses somebody goes on calling on the channel the two shared. But they *listened* on 88.0, because the group was gone now that the other was dead. They called for days and could not hear you answer. When somebody asks a question, check that they are still there for the reply.
- The game remembers the id of every radio line you ever heard, in your save, for good. We nearly filled it with thousands. Our number now travels in another field, which the game reads and forgets.
- Told the truth about the dead, somebody who was angry with you did not answer at all. True to the sums, and wrong. What a person has been waiting to hear, they answer, whoever says it.

**Try it.** In `HN_Air.lua` set `Air.BASE = 40` and call out: now everybody answers strangers. Then try -20.

## Radio 2. A window that draws itself only when something is new

**What we built.** The radio window: a dial you can click and turn, the channels you know, what was said, and what you could say.

**Drawing happens sixty times a second, thinking does not.** Working out the text (which lines fit, how long each is) is slow. So everything the window shows is boiled down to one short text, and twice a second we ask whether that text is still the same:

```lua
if sum(s, ch) ~= self.sum then self:fill() end
```

`sum` is glued together from the number of lines heard, the channel, who you are talking to. One compare instead of a hundred, and nobody has to remember to say "please draw again" after every change.

**The scan is not a trick.** We could have made Scan jump to a survivor. It only sweeps, and when somebody somewhere really says something within reach, it stops there. It is the same function that carries every line to you, wrapped once more: `local toYou = Air.toYou`.

**A picture without the game.** The test catches every rectangle and every word the window draws, writes them to a file, and a small script paints them. That is how the doubled name ("Ann Hale: Ann: ...") was found, with every check green. Look at the thing, not only at the numbers.

**Try it.** In `HN_RadioUI.lua` set `RU.WIDE = 60` for a wide window, or `RU.SCAN_MS = 20` for a hurried needle.

## Radio 3. Listening at the one door everything goes through

**What we built.** Do enough of one thing where people can see it, and they give you a name: the Butcher of Rosewood, the Angel of Muldraugh. The name travels by mouth and by radio, and gets to places before you do.

**We did not go looking for the deeds.** A blow, a theft, a broken promise and a saved life happen in eight different files. But all of them end in one of two functions, because somebody holds it against you or for you. So there we stand and listen:

```lua
local add = Grudge.add
Grudge.add = function(rec, who, harm, now, how)
    local v = add(rec, who, harm, now, how)
    if isYou(who) and ... then Fame.deed(rec, Fame.bad(harm, how)) end
    return v
end
```

It also gives us the best rule for nothing: a deed nobody saw does not count, because then nobody holds it.

**One deed, five witnesses.** Five people see one killing, so the function runs five times. It counts once, because the five come within ten game minutes of each other: `if now - d.at > Fame.SAME then d.n = d.n + 1 end`.

**What went wrong.** We wrapped `Meet.seesYou`, and nothing happened. Another file had taken a copy of that function long before, and kept calling the copy: `Sense.onSee = Meet.seesYou`. Changing a name in a table does not change what others have in their pocket. Look for who calls it, and by which name.

**Try it.** In `HN_Fame.lua` set `Fame.NEED.angel = 1` and give somebody a can of beans.

## Radio 4. A promise you carry in your pocket

**What we built.** Somebody who is dying beside you, and knows it, says so. If there is somebody they love who is not there, they ask you to tell them. Then it is up to you.

**Where does an errand live?** Not in a quest list. It is one line kept with your character, under the id of the person it is *for*:

```lua
book()[whom] = { from = Store.fullName(rec), id = rec.id, at = Places.now() }
```

When you talk to anybody, one question is asked: is there a line under your id? So nothing has to follow you about, count down or remind you. The errand is simply there when you meet the right person, and never otherwise.

**The name has to be copied.** We keep `from` as text, not only the id. By the time you tell the story, the one who died is off the list of people, and an id would lead to nobody.

**What went wrong.** The first version asked "are they bleeding?" So somebody dying of a bite, with every wound bandaged, went without a word. Ask what you mean (are they dying), not the usual reason for it.

**Try it.** In `HN_LastWords.lua` set `Last.HP = 70` and stand by somebody with a bad cut.

## Radio 5. A pretend game that is too kind

**What happened.** The radio had 154 checks, all green. Then two readers who had not written it went through it, and found twenty-four faults a player would meet. In rain your radio window would have gone deaf. A walkie you find would have been on a channel where nobody is. Calling into the dark for a week made strangers fond of you.

**Why the checks did not see it.** They run against a pretend game, and we had written that too. Ours always handed our number back with the words. The real one throws it away when the weather is bad. So the pretend game does it now as well:

```lua
if BADWEATHER then codes, text = "", "h..lo <bzzt>" end
```

First make the pretend game as rude as the real one. Then fix the code.

**The way round it.** The game carries a line while the call that sends it is still running. So we remember what we are sending, and forget it right after:

```lua
Air.sending = m
HN.tryOnce("air.transmit", Air.transmit, m, text)
Air.sending = nil
```

Whatever comes out of your set in between is ours, with a number or without.

**Another one to remember.** "They heard your voice" had been written down as "they met you", because that function was at hand. Meeting makes friends, so shouting at strangers made friends. When you borrow a function, look at everything it does, not only at the part you want.

**Try it.** In `HN_Air.lua` set `Air.BESIDE = 0` and call your friends while they stand next to you.
