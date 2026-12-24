# Making it a conversation (v0.3.0)

Joe, 2026-12-24: "Talking seems unnatural, meaning there's no continuation to the chat." Counted that day: 354 of 423 conversations were two of their lines deep, and then you were back at a list of topics that had nothing to do with what was just said.

Read first: `round3/HOW.md` (the world, the tone, the eight voices, the form, the facts), then this.

## Three things to write

**1. Where it leads.** A `lead` names another conversation, and what the player says to get there *from here*:

    thread job
      ask   What did you do, before all this?
      lead  before.firstjob : Was that always the plan?
      lead  before.hometown if not they.wary : Was that back in your home town?
      step start
        ...
      step really
        they said.stung
        quiet

- Before the first `step` it belongs to the whole conversation: offered wherever it ends. Inside a step it belongs to that ending only, and takes the place of the others there.
- The target must have an `ask`. What the player says must fit two things: what was just said here, and the *first answer* of the target (it is the same answer as if the player had asked it the usual way). The catalogue shows both. If the answer would not fit your words, change your words or pick another target.
- Two to four for each conversation, the best first; three at most are shown. They are left out by themselves when the target is not allowed now (its `when`, or had lately), so give more than one, and do not put a doubtful one alone.
- A lead sounds like listening: it picks up a word, a place, a feeling from what they said. Not a new subject.
- `quiet` in a step: from here it leads nowhere. Put it where the player hurt them or was sent away.

**2. They go on by themselves.** A `turn` names a conversation they may bring up in the same breath, right after their last line:

      turn  before.yours

- The target must have a `raise` (they open it). Their last line here and the first line there are read as one thing said: "Six years at the plant. / And you? What did you do?"
- Asking back is the best of these: people who answer five questions and never ask one are not talking to you. Add such conversations where they are missing: `raise` with facts, no `ask`, two to four deep, with answers the player would give of themselves (`do about ...` where it fits).

**3. Deeper.** A conversation that is over after two of their lines goes on: three as a rule, four or five for the ones that matter. Put picks on what are now last steps, and write the steps they lead to.

- Deeper means closer, not longer. Something concrete comes out that was held back: a name, a sound, what was on the stove. Or it turns: a joke, a dodge, they ask you. The last line of a conversation should be worth getting to.
- Not everybody goes all the way: a step can be only for those who trust you (`pick deeper if they.open : ...`), with another pick for the rest.
- The player's picks differ in what they do: one asks on, one gives something of their own, one lets it be. Letting it be is a good answer and gets a good last line.

## The rules that catch people out

- Every new thought in all **eight voices, two wordings each** at the least. A line is at most 75 letters, a slot counts as 14. No wording twice anywhere in all the files.
- Whoever hears only the question and the answer must understand it (Joe marked the first terse voice "Makes no sense"). No riddles.
- Americans, Kentucky, 1993: "around", not "round"; "I've got", not "I've a"; "right away"; "yard"; "mail"; "flashlight"; "anymore"; "I'd rather", not "I'd sooner"; "a little"; "do you have". No "shan't", "whilst", "quite", "rather" for "fairly". Not thick dialect either.
- Everything that is there stays. Do not rename or renumber: put new wordings and picks after the old ones. (The names of steps and words are what the tests and the player's marks hang on.)
- After a change: `/c/lua51/lua5.1 tools/talk.lua` in your own copy. It says OK, or names the faults.
