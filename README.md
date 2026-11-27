# vetusiacardlanguagebuilder2

Turns a Prolog predicate into a small command language. Each command is a
**card**, and every language has docs, a chat translator and a REPL.

It also has **VetusiaCard**, a LucianOS app for building chatbots by drag and
drop in a HyperCard-style environment. Its chatbots run a Prolog algorithm's
command language, and all of its Prolog runs on
[pl2detlog](https://github.com/luciangreen/pl2detlog). See
[VetusiaCard](#vetusiacard-the-web-app) below.

This is a rewrite of
[vetusiacardlanguagebuilder](https://github.com/luciangreen/vetusiacardlanguagebuilder)
aimed at being more intuitive. It changes these things:

- **Any term works as data,** and data can be space-delimited (see below).

- **You name the arguments in the head.** Write
  `prepare_numbers(numbers, minimum, output)` and the cards become
  `load numbers <list>` and `set minimum <number>`. You don't need dicts,
  option names or source scanning to get readable commands.
- **One card list drives everything.** The parser, renderer, docs, `commands`,
  `explain` and chat all read the same `card(Id, Words, ArgTypes, Purpose)`
  terms, so they can't disagree.
- **State is a plain value.** `state(Inputs, Result, History)` is passed in and
  out of each step and nothing is asserted. Every step is a function, which
  is what makes the proofs possible.
- **Errors say what to do.** A wrong argument shows the card's usage, for
  example `error(usage('set minimum <number>'))`. Missing inputs are listed,
  for example `error(missing([numbers]))`.
- **It is proved and tested.** `PROOFS.md` has 8 theorems: round-trip
  parsing, errors keep the state, totality and determinism, and more. The
  test suite has 200 I/O pairs plus a property check for each theorem.
- **It has no extra library dependencies.** There's no `pcre` and no dicts;
  it runs on SWI-Prolog and on the pl2detlog interpreter.

## Quick start

```prolog
?- [examples/list_tools].
?- run_example.
ok([5,8])
ok(lines([load numbers [8,2,5,1],set minimum 3,run,show result]))
?- repl.
list_tools: type "commands" to see the cards, "help" for docs, "quit" to leave.
list_tools> load numbers [8,2,5,1]
set numbers = [8,2,5,1]
list_tools> set minimum 3
set minimum = 3
list_tools> prepare numbers
= [5,8]
list_tools> chat run "sort 9 4 6 below 5"
set numbers = [9,4,6]
set minimum = 5
= [6,9]
= [6,9]
list_tools> set minimum lots
Usage: set minimum <number>
list_tools> quit
Bye.
```

In your own code:

```prolog
:- use_module(vclb2).

prepare_numbers(Input, Minimum, Output) :-
    include(at_least(Minimum), Input, F), sort(F, Output).
at_least(M, V) :- V >= M.

?- algorithm_language(list_tools, prepare_numbers(numbers, minimum, output), [chat(true)]),
   language_repl(list_tools).
```

## The cards

For `prepare_numbers(numbers, minimum, output)` with `chat(true)`:

| Card | What it does |
|---|---|
| `load numbers <list>` | Sets an input. Data arguments use `load`. |
| `set minimum <number>` | Sets an input. Settings (`minimum`, `max`, `n`, `limit`, …) use `set`. |
| `run` or `prepare numbers` | Runs the algorithm. The predicate's own name works too. |
| `show result` | Shows the latest result (`none` before the first run). |
| `history` | Lists the successful `load`, `set` and `run` commands. |
| `commands`, `help` | Lists the cards, or shows the Markdown docs. |
| `reset`, `quit` | Clears everything, or leaves the REPL. |
| `chat preview "<text>"` | Shows the commands a sentence becomes. |
| `chat explain "<text>"` | Shows the same commands, with a heading. |
| `chat run "<text>"` | Runs the commands, starting from a fresh state. |

**Any term is data, and data can be space-delimited.** A value is written as
Prolog writes it, and the items of lists and arguments of compounds can be
separated by spaces instead of commas:

| You type | The value |
|---|---|
| `load numbers [8,2,5,1]`, `load numbers [8 2 5 1]`, `load numbers 8 2 5 1` | `[8,2,5,1]` |
| `load numbers 5` | `[5]` |
| `load pairs [a-1 b-2]` | `[a-1,b-2]` |
| `load shape box(2 3)`, `load shape box(2, 3)` | `box(2,3)` |
| `load name 'Bob Smith'` | `'Bob Smith'` |
| `load name Bob Smith` | `['Bob','Smith']` (several words make a list) |
| `load name [Ann Ben]` | `['Ann','Ben']` (capitalised words are data, not variables) |
| `chat run sort 3 1 2 below 2` | the text `'sort 3 1 2 below 2'` (no quotes needed) |

Brackets and quotes keep a term together however it is spaced. Commands are
always written back in the exact form (`load numbers [8,2,5,1]`), which parses
to the same command (PROOFS.md, T3).

**Argument types** come from the argument's name:
- `number`: `minimum`, `maximum`, `min`, `max`, `threshold`, `limit`, `count`,
  `n`, `size`, `length`, `number`, `amount`.
- `list`: `input`, `numbers`, `items`, `list`, `values`, `xs`, `elements`.
- `value`: anything else. A value can be a number, a list or a word, and
  `"quoted text"` is one value.

If the head's arguments are variables, the names come from
`arg_names([...])` or default to `input, arg2, …, output`. The last argument
is the output when there are two or more arguments.

**Chat** is a deterministic matcher, not a language model:
- Every number in the sentence goes into the first list input.
- `below N`, `under N`, `minimum N`, `at least N`, `above N`, `over N` or
  `from N` sets the first number input.
- Then the commands `run` and `show result` follow.

## API (`vclb2`)

| Predicate | |
|---|---|
| `algorithm_language(+Name, :Head, +Options)` | Builds a language and stores it under `Name`. Options: `chat(Bool)`, `description(Text)`, `arg_names(List)`. |
| `make_language(+Name, :Head, +Options, -Lang)` | The same, but returns the term instead of storing it. |
| `run_language_command(+L, +S0, +Text, -S, -Result)` | Runs one line. |
| `session(+L, +Texts, -Result)` / `session(+L, +Texts, -State, -Result)` | Runs lines from a fresh state. |
| `chat_to_commands(+L, +Mode, +Text, -Result)` | Mode is `preview`, `explain` or `run`. |
| `language_commands(+L, -Syntaxes)`, `language_examples(+L, -Lines)`, `language_documentation(+L, -Markdown)`, `explain_language_command(+L, +Text, -Explanation)` | Card lists, an example line per card, and docs. |
| `language_repl(+L)` | Starts the REPL. |
| `save_language(+L, +File)`, `load_language(+File, -Lang)`, `build_language(+L, +Dir)` | Saves and loads a language. `build_language` writes `docs.md`, `commands.pl` and `language.pl`. |
| `file_language(+File, +Name/Arity, +Options, -Lang)` | Loads a file and names the arguments from the first clause's head variables. |
| `initial_state(-S)` | Gives the empty state. |

`L` is a language term or a stored name.

**Results** are `ok(Value)` or `error(Reason)`:
- `set` gives `ok(set(Name, Value))`.
- `run` gives `ok(Output)`, or `error(missing(Names))`,
  `error(failed(P/A))` or `error(exception(P/A))`.
- `commands`, `history` and `chat preview` give `ok(lines(List))`.
- `help` and `chat explain` give `ok(text(Atom))`.
- `chat run` gives `ok(results(List))`.
- A wrong argument gives `error(usage(Syntax))`, and an unknown line gives
  `error(unknown(Text))`.

To run the algorithm somewhere else, define `vclb2_algorithm_hook(:Goal, -Res)` in
`user` (Res is `true`, `false` or `caught`). VetusiaCard uses this hook to run each
goal compiled to C by pl2detlog.

## VetusiaCard: the web app

VetusiaCard is this repo's LucianOS app (`index.html`, `app.js`, `web/`). Install it
from **Apps › App Store** (id `vetusiacard`), or put this repo beside lucianos-web
(`sources.json` maps `vetusiacard` to this repo's folder).

**Edit mode** follows HyperCard:
- **Cards** are the conversation's screens. Each card has what the bot says, with
  `{name}` showing a saved answer.
- Drag **Button**, **Field**, **Text** or **Image** from the toolbar onto a card,
  move items by dragging them, and change them in the inspector.
  - A field asks a question and saves the answer.
  - A button can go to a card, run a command, run a Prolog or Starlog goal,
    open a LucianOS app, or say something.
- **Map** shows the cards as boxes with arrows for their links. Drag the boxes
  to arrange them. To link a button, drag it from a box onto another card.
- **Script** holds a card's Prolog:
  - `on_card(Card, Vars, Say)` is something extra the bot says when the card
    opens.
  - `on_text(Card, Vars, Text, Say)` replies to typing that no button took.
- **Algorithm** takes a Prolog file and ranks its predicates, most central
  first. Choose one, name its arguments, and VCLB2 builds its command language.
- **Export** gives:
  - a web page of the chatbot that runs on its own;
  - the stack (`.vcard.json`);
  - a chatbot plug-in (`.vcplugin.json`);
  - the algorithm.
- Stacks are saved in `Documents/VetusiaCard/`. `examples/vetusiabot.vcard.json`
  is the stack in the storyboard.

**Run mode** is the chat:
- a button for each of the card's replies;
- the algorithm's **commands** as buttons:
  - a whole command (`show result`, `prepare numbers`) runs when pressed;
  - a command that takes values (`load numbers …`) puts its words in the box
    for you to finish;
- **examples** to try, one for each command;
- a **Prolog** pane showing the route each goal ran on, and how long it took.

**Prolog is compiled to C.** It uses three pl2detlog interpreters in the page:
1. One runs VCLB2 (`prolog/vcweb.pl`), which parses commands and keeps the state.
2. One runs only the algorithm.
3. One runs only the cards' scripts.

Each goal of the algorithm or a script is compiled to C (pl2detlog's `toC`
export of the goal's Detlog MNN conversion), and its first run is checked
against Prolog. Where it runs:
- **Native C** when there is a C compiler:
  - on the LucianOS server, through `/api/c`, which compiles each program
    once and caches it (turn it off with `"cCompiler": false` in LucianOS's
    `config.json`);
  - or in a host that sets `globalThis.VC_NATIVE_C` to
    `{ compile(code), run(handle, args) }` (the Node tests use `cc`).
- Otherwise **pl2detlog's C route in JavaScript** (`C (JS)`), for example in
  LucianOS on the web, which has no server. A goal whose predicates have no C mode there (a closure such
  as `include/3`) runs on the Detlog MNN, but it does compile and run as native C.
- **Prolog**, when a goal can't be converted (one with side effects such as
  `random/1` or `assert/1`), or when the C route's answer differs from Prolog's.
  The trace says why.

In run mode, the Prolog pane shows each goal's route. **Show C** opens the C
program it compiled to, and **Export › Algorithm compiled to C** downloads it.

**A Visual Starlog presentation becomes a plug-in for the LucianOS chatbot**
when you open it, so VCLB isn't used for it:
- The Starlog is read and worked out in Prolog (`prolog/vs2stack.pl`): `:` joins
  text, `&` joins lists, `>>` chains.
- Each slide becomes a card, with Next and Back buttons, a button for each
  `run(Goal)` and `open(App)`, and what the character says.
- In run mode, the stack talks through the one LucianOS chatbot. You can say
  "next", "back" or a slide's name to it, or type in the chat pane.

Tests: `npm test` runs the model, the chat runtime, and the engine on
pl2detlog, including native C when `cc`, `gcc` or `clang` is installed. Set `$PL2DETLOG`, or put `lucianos-web` or `pl2detlog` beside this
repo.

## Folder loader

`./load.sh` is the new version of the original `load.pl`. Its prompt takes
these commands:
- `load <folder>`: finds the `.pl` files in that repository and asks you to
  choose one. It then ranks the file's predicates, most central first, using
  `5·callers + 2·callees + clauses`. After you pick one, it opens that
  predicate's card language. The choice is saved in `<folder>/config.vclb`,
  so the next `load` of the same folder goes straight to the language.
- `tab [prefix]`: lists folders, most used first.

It looks in `~/Dropbox/GitHub/` and `~/Dropbox/GitHub-private/` by default.
Use `set_base_paths/1` to change that.

## Tests and proofs

```sh
swipl -q tests/run_tests.pl                                   # SWI-Prolog
node ../lucianos-web/web/lib/pl2detlog-run.js tests/run_tests.pl   # or pl2detlog (as .cjs)
```

This runs the 200 I/O pairs in `tests/io_pairs.pl` and the 10 property checks
in `tests/properties.pl`, which match the theorems T1–T8 in `PROOFS.md`. It
exits with status 1 if anything fails.

On the pl2detlog interpreter, all 200 pairs and all 10 properties pass.

The expected outputs come from `tests/oracle.py`, which is a second,
separately written implementation of the rules. To change or add pairs, edit
`tests/gen_io.py` and run `python3 tests/gen_io.py`.

## Layout

```
vclb2.pl            public API
src/names.pl        program names, argument names and types
src/values.pl       number and list syntax (read and write)
src/tokens.pl       command-line tokens
src/cards.pl        cards, syntax, rendering
src/parse.pl        text -> command
src/state.pl        state(Inputs, Result, History)
src/lang.pl         the language term
src/run.pl          execute/5, the runtime
src/chat.pl         sentence -> commands
src/docs.pl         Markdown docs, explain
src/scan.pl         call-graph ranking, head argument names
src/repl.pl         REPL
src/loader.pl       folder loader (load.pl, load.sh)
index.html, app.js  VetusiaCard, the LucianOS app
web/                its stack model and chat runtime, and the pl2detlog engine
prolog/             its Prolog: vcweb.pl (driver), vs2stack.pl (Visual Starlog), json_out.pl
examples/           list_tools example
tests/              runner, 200 I/O pairs, properties, oracle, fixture
PROOFS.md           theorems and proofs
```

## License

BSD-3-Clause.
