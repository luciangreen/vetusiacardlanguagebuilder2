# vetusiacardlanguagebuilder2

Turns a Prolog predicate into a small command language. Each command is a
**card**, and every language has docs, a chat translator and a REPL.

This is a rewrite of
[vetusiacardlanguagebuilder](https://github.com/luciangreen/vetusiacardlanguagebuilder)
aimed at being more intuitive. It changes these things:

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
  it runs on plain SWI-Prolog (8.x or later).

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
| `language_commands(+L, -Syntaxes)`, `language_documentation(+L, -Markdown)`, `explain_language_command(+L, +Text, -Explanation)` | Card lists and docs. |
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
swipl -q tests/run_tests.pl
```

This runs the 200 I/O pairs in `tests/io_pairs.pl` and the 9 property checks
in `tests/properties.pl`, which match the theorems T1–T8 in `PROOFS.md`. It
exits with status 1 if anything fails.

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
examples/           list_tools example
tests/              runner, 200 I/O pairs, properties, oracle, fixture
PROOFS.md           theorems and proofs
```

## License

BSD-3-Clause.
