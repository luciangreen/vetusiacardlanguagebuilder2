# Proofs

Each theorem below is proved by hand from the code, then checked by a
property in `tests/properties.pl` over a finite domain. The 200 I/O pairs in
`tests/io_pairs.pl` check specific cases. Their expected values come from
`tests/oracle.py`, a second implementation of the same rules written
separately, so each value has to agree between two programs.

Notation: `S` and `S0` are states `state(Inputs, Result, History)`, and `L` is a
language term `lang(...)`.

The tests run on SWI-Prolog and on the [pl2detlog](https://github.com/luciangreen/pl2detlog)
interpreter (`node pl2detlog-run.js tests/run_tests.pl`). On pl2detlog
all 200 I/O pairs and all 9 properties pass.

---

## T1. Program names are valid and normalising is idempotent

**Claim.** For every atom `A`, `normalise_name(A, N)` gives an `N` that
1. matches `[a-z][a-z0-9_]*`,
2. contains no `__`,
3. does not end in `_`,

and `normalise_name(N, N)` holds.

**Proof.**
*Validity.* `name_code/2` maps each code to `a-z`, `0-9` or `_` (its last
clause gives `_` for every other code). So after the `maplist` step, every
code is in the alphabet `[a-z0-9_]`.
`collapse_underscores/2` rewrites `__` to `_` until none is left. It
terminates because each step makes the list shorter, and it only removes
codes, so the alphabet is kept. That gives (2).
`trim_underscores/2` removes leading `_`, reverses, removes leading `_`
again and reverses back. That removes the trailing `_`s too, so the result
has no `_` at either edge. It cannot create `__`.
`valid_start/2` handles three cases:
- the empty list becomes `program`;
- a list starting with `a-z` is kept;
- otherwise the first code is a digit (it is not `_` after trimming, and not
  a letter), and `p_` is put in front.

  In the third case the new string still has no `__`, because the old first
  code was a digit, and it still does not end in `_`. That gives (1) and (3).

*Idempotence.* Take `N` satisfying (1)–(3). Every code of `N` is already in
the alphabet, so `name_code` is the identity on it. Because of (2), collapsing
changes nothing. Because `N` starts with a letter and (3) holds, trimming
changes nothing. Because `N` starts with a letter, `valid_start` keeps it.
So `normalise_name(N, N)`. ∎

*Checked by:* `t1_names_valid`, `t1_names_idempotent`, I/O pairs 1–22.

---

## T2. Tokenizing joined tokens gives the tokens back

**Claim.** Let `Ts` be a list of atoms. Each one is *balanced*: its quotes
close, and its brackets `( [ {` close. None has white space outside its
quotes and brackets, and none starts with `"`. Then joining `Ts` with single
spaces and tokenizing gives `Ts`.

**Proof.** By induction on `Ts`.
- `[]` gives `''`, which tokenizes to `[]`.
- `[T|Ts']`: the text starts with `T`. `T` does not start with `"`, so
  `chunk/5` reads it.

  `chunk/5` keeps a depth and a quote state. It stops only at white space
  seen at depth 0 outside a quote, or at the end of the text. `T` is
  balanced, so the depth and quote state are back to 0 and none at its last
  code. `T` has no white space outside its quotes and brackets, so `chunk`
  does not stop inside it. The next code is either the separating space or
  the end, so the token read is exactly `T`. `skip_white` drops the space,
  and the induction hypothesis applies to the rest. ∎

*Checked by:* `t2_tokenize_words` (plain words, `f(a, b)`, `[1 2]`,
`'B c'`), I/O pairs 69–80 and 182–183.

---

## T3. Rendering a command and parsing it gives the command back

**Claim.** Let the algorithm's predicate not be named `show_result`,
`history`, `commands`, `help`, `reset` or `quit` (see step 2). Let `C = command_term(Id, Vs)` for a card `card(Id, Ws, Ts, _)`,
where every value is a ground term of its type. For `text`, the value is
an atom without `"`. Then `render_command(Cards, C, T)` and
`parse_command(Cards, T, C')` give `C' == C`. Values can be any ground term:
`f(x, 'Y z')`, `[a-1, "s"]`, `"str"`, `'Bob Smith'`, `-(1)`.

**Proof.**
1. `render_command` picks the first card `K` whose id builds `C`, and writes
   `K`'s words followed by each value.
   - A `text` value is written in double quotes.
   - Any other value goes through `render_value/2`. That writes the value
     with `~q` (`writeq`), then puts it in parentheses if it would start with
     `"` or has white space outside its quotes and brackets.

   `writeq` output is balanced, and the parentheses are balanced. So each
   written value is a token in the sense of T2 (the text one is quoted from
   its start), and the line tokenizes to `K`'s words followed by one token
   per value.
2. **Exact reading** is tried first, card by card in order.
   - Two cards can only both match the same tokens if they have equal words
     and the same number of arguments.
   - Input cards differ in their words, because argument names are distinct.
     Input cards have one argument, and the others have none.
   - So the only possible clash is between the predicate's action card and a
     core card with the same name. The precondition rules that out, which
     leaves only the two `run` cards when the predicate is called `run`.
     Those build the same command.
3. Each type reads its token back.
   - `number`: `writeq` of a number is in `parse_number`'s syntax.
   - `text`: the token is the value.
   - `value` and `list`: `element_value/2` and `parse_list/2` work in this
     order.
     - A number is read as a number.
     - A *plain word* (letters, digits and `_`) is read as the atom of that
       text. `writeq` writes an atom without quotes only when it is a plain
       word starting with a lower-case letter, so that is the same atom.
       Capitalised atoms (`'Capital'`) and atoms of digits (`'7'`) are quoted
       by `writeq`, so they are not plain words.
     - Anything else goes to `data_term/2`. Its first attempt,
       `term_string/3`, reads `writeq`'s text back to the same term. This is
       `writeq`'s defining property for ground terms with the standard
       operators; the added parentheses don't change the term. The value is
       ground, so `name_variable/1` has nothing to bind.

   So `C' == C`. The space-delimited reading in `parse_command/3` is only
   tried when exact reading fails, so it never applies to rendered
   commands. ∎

*Checked by:* `t3_round_trip` (every card of nine languages with sample
values, compound terms, strings, quoted and capitalised atoms, and `-(1)`
included), I/O pairs 119–128 and 197–199.

---

## T4. A failed command does not change the state

**Claim.** If `execute(L, S0, C, S, error(E))`, then `S == S0`.

**Proof.** By cases on the clause of `execute/5` that runs. Each clause cuts
after its head, so exactly one clause runs.
- `set_input`: both error branches bind `S = S0`.
- `run`: the `missing` branch and the algorithm-failure branch both bind
  `S = S0`. Only `Outcome = value(V)` changes the state, and that branch
  returns `ok(V)`.
- `show_result`, `history`, `commands`, `help`, `quit`: the head has the same
  `S` in both positions and the result is `ok`.
- `reset`: the result is `ok(reset)`.
- `chat`: the `preview` and `explain` modes return `S` unchanged with an `ok`
  result. The `run` mode returns `ok`. An unknown mode returns `S` unchanged
  with an error.
- The catch-all clause returns `S` unchanged with an error.

`run_text/5` binds `S = S0` on both of its parse-error branches. ∎

*Checked by:* `t4_error_keeps_state` (16 commands × 4 states), session-state
I/O pairs 159–164.

---

## T5. History only grows, except on reset and chat run

**Claim.** If `C` is not `reset` and not `chat(run, _)`, and
`execute(L, S0, C, S, _)`, then the history of `S0` is a prefix of the history
of `S`.

**Proof.** The only clauses that change the history are the `ok` branches of
`set_input` and `run`. Both use `add_history/3`, which gives `H0 ++ [Entry]`.
Every other clause either returns `S0` unchanged (prefix with nothing added)
or is excluded (`reset` and `chat(run, _)` start from a fresh state by
design). ∎

*Checked by:* `t5_history_grows`.

---

## T6. `execute/5` is total and deterministic

**Claim.** For every language `L`, every state `S0` and every command `C`,
`execute(L, S0, C, S, R)` has exactly one solution.

**Proof.**
*At most one solution.* Each clause cuts immediately after its head match. The
cut commits to that clause and stops any later clause from also producing a
solution.

*Exactly one solution.* Within each committed clause, every subgoal is
deterministic and cannot fail:
- `memberchk/2` is used inside if-then-else conditions, so its failure takes
  the else branch.
- `exclude/3`, `maplist/3`, `put_input/4` and `add_history/3` are
  deterministic on bound inputs.
- In `call_algorithm/3`, the user's goal runs inside
  `catch((G -> true ; false), _, caught)`. Success, failure and exceptions all
  become one `Res` value with no choice points left. `outcome/6` then cuts.
- `history_line/3` uses `render_command/3`, which cuts after it finds a card,
  inside an if-then-else. A history entry that no card of `L` can write (a
  state made with another language) is written as a term instead, so it never
  fails. The property check found this case; earlier, `history` failed on it.
- `translate/3` is deterministic: `take_threshold/3` cuts on its matching
  clause, and the remaining steps are if-then-else, `include` and `maplist`.

The last clause of `execute/5` matches any command, so every command has at
least one clause. ∎

*Checked by:* `t6_execute_total_det`, which counts the solutions with
`findall` for 9 languages × 4 states × 16 commands.

---

## T7. Chat translation is total and ends with `run, show result`

**Claim.** For every input list `Ins` and every text `T`,
`translate(Ins, T, Cs)` succeeds and `Cs` ends with `[run, show_result]`.

**Proof.**
- `chat_words/2` always succeeds: each step is a total map, split or filter on
  a code list.
- `take_threshold/3` always succeeds. The empty list matches the first
  clause. A non-empty list matches the third clause whenever the second one
  fails, so the recursion reaches `[]`.
- The two if-then-elses each give a list in both branches.
- The final `append([Load, Set, [run, show_result]], Cs)` puts
  `[run, show_result]` last. ∎

*Checked by:* `t7_chat_ends_run_show` (5 input lists × 5 sentences), I/O pairs
165–176.

---

## T8. The ranking is a sorted permutation of the defined predicates

**Claim.** `rank_clauses(Cs, R)` gives each predicate defined in `Cs` exactly
once, in descending score order. Ties are broken by `Name/Arity` in standard
order.

**Proof.**
- `Defined` is the `sort/2` of the clause heads' indicators, so it has no
  duplicates.
- `findall` builds one `-Score-PI` pair for each element of `Defined`.
- `msort/2` orders the pairs by `-Score` ascending, which is `Score`
  descending, and then by `PI`. `msort` keeps all elements.
- `pairs_values/2` drops the keys and keeps the order.

So `R` is a permutation of `Defined`, sorted as claimed. The score depends
only on `Cs`, so the ranking is a function of the file. ∎

*Checked by:* `t8_ranking_sorted`, I/O pair 191.
