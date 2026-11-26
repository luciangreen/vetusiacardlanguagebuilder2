# Proofs

Each theorem below is proved by hand from the code, then checked by a
property in `tests/properties.pl` over a finite domain. The 200 I/O pairs in
`tests/io_pairs.pl` check specific cases. Their expected values come from
`tests/oracle.py`, a second implementation of the same rules written
separately, so each value has to agree between two programs.

Notation: `S` and `S0` are states `state(Inputs, Result, History)`, and `L` is a
language term `lang(...)`. "Plain value" means a number matching
`-?[0-9]+(\.[0-9]+)?`, an atom without white space, `"`, `[`, `]` or `,`, or a
flat list of plain values.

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

## T2. Tokenizing joined plain words gives the words back

**Claim.** If `Ws` is a list of atoms with no white space and none starting
with `"` or `[`, then joining them with single spaces and tokenizing gives
`Ws`.

**Proof.** By induction on `Ws`.
- `[]` gives the text `''`. `skip_white` leaves `[]`, so the result is `[]`.
- `[W|Ws']` gives the codes of `W`, then a space if `Ws'` is non-empty, then
  the rest. `W` does not start with a quote or a bracket, so `token/3` uses
  `word/3`. `word/3` takes codes up to the first white space or the end, which
  is exactly `W`, because `W` contains no white space. What is left is either
  empty or a space followed by the joined `Ws'`. `skip_white` removes the
  space, and the induction hypothesis applies to the rest. ∎

*Checked by:* `t2_tokenize_words`, I/O pairs 69–84.

---

## T3. Rendering a command and parsing it gives the command back

**Claim.** Let the algorithm's predicate not be named after a core card (see
step 3). Let `C = command_term(Id, Vs)` for a card `card(Id, Ws, Ts, _)`,
where every value in `Vs` is a plain value of its type (any atom without `"`
for `text`). Then `render_command(Cards, C, T)` and
`parse_command(Cards, T, C')` give `C' == C`.

**Proof.**
1. `render_command` picks the first card `K` whose id builds `C` with the
   same number of arguments. It writes `K`'s words, then each value: the
   value's `render_value` for `number`, `list` and `value`, or the value in
   double quotes for `text`.
2. Every rendered value is one token:
   - A rendered number or plain atom has no white space, and it does not start
     with `"` or `[`. So it is one word (as in T2).
   - A rendered list is `[` followed by elements separated by commas, with no
     spaces, then `]`. Plain elements contain no brackets, so `bracket/4`
     reads up to the matching `]` and stops there.
   - A `text` value is quoted. The value contains no `"`, so the quoted token
     ends at the closing quote and has the quotes removed.

   So `tokenize(T)` gives `K`'s words followed by one token per value.
3. `parse_command` tries the cards in order. Take any card `K0` that comes
   before `K` and matches `T`.
   - `K0`'s words must be a prefix of `T`'s tokens.
   - `K0` must have exactly as many types as there are tokens left.
   - Its parsed values must make `command_term(Id0, V0s)`.

   Two cards can match the same tokens only if they have the same word list
   and the same number of arguments. Cards made from different arguments
   differ in their words (argument names are distinct). Input cards have one
   argument, and action and core cards have none. So the only possible clash
   is between the predicate's action card and a core card, which happens when
   the predicate is itself called `show_result`, `history`, `commands`,
   `help`, `reset` or `quit`.

   **Precondition:** the predicate does not have one of those six names.
   Under it, the only cards with equal words are the two `run` cards when the
   predicate is `run`. They share the id `run`, so they build the same
   command. So any `K0` that matches builds `C` as well.
4. For `K` itself, each type reads its token back to the original value:
   - `number`: `parse_number` reads exactly the syntax that `render_value`
     writes for a number.
   - `list`: `parse_list` splits on `,`, trims each element and reads it as a
     number or an atom, which is what `render_value` wrote.
   - `value`: a number is tried first, then a list, then an atom. A plain
     atom is neither a number nor a list, so each kind comes back as itself.
   - `text`: the token is the value.

   So `C' == C`. ∎

*Checked by:* `t3_round_trip` (every card of nine languages and every sample
value of its type), I/O pairs 119–128.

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
- `render_command/3` cuts after it finds a card. Every command in a history
  was built from a card of `L` (by T3's construction), so a card is always
  found.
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
