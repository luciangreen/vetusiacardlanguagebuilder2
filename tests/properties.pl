% Executable checks of the theorems in PROOFS.md, over finite domains.
% Each property(Name) succeeds when the law holds for every case.

property_name(t1_names_valid).
property_name(t1_names_idempotent).
property_name(t2_tokenize_words).
property_name(t3_round_trip).
property_name(t3_examples_parse).
property_name(t4_error_keeps_state).
property_name(t5_history_grows).
property_name(t6_execute_total_det).
property_name(t7_chat_ends_run_show).
property_name(t8_ranking_sorted).

name_samples(['Hello World', 'a-b', '__', '9lives', 'x', 'ABC_def', 'a..b', '', '_a_', 'q1 2',
              'Mixed-Case Name', '---x---', 'z9', 'Ünï', 'tab\there']).

prop(t1_names_valid) :-
    name_samples(Ss),
    forall(member(S, Ss),
           ( vclb2_names:normalise_name(S, N),
             atom_codes(N, [C|Cs]),
             C >= 0'a, C =< 0'z,
             forall(member(X, Cs), (X >= 0'a, X =< 0'z ; X >= 0'0, X =< 0'9 ; X =:= 0'_)),
             \+ sub_atom(N, _, _, _, '__'),
             \+ sub_atom(N, _, 1, 0, '_') )).

prop(t1_names_idempotent) :-
    name_samples(Ss),
    forall(member(S, Ss),
           ( vclb2_names:normalise_name(S, N),
             vclb2_names:normalise_name(N, N2),
             N2 == N )).

plain_words([[load], [load, numbers, x], [a, b, c, d], [run, it], ['X1', y2], ['f(a, b)', '[1 2]', x], ['\'B c\'']]).

prop(t2_tokenize_words) :-
    plain_words(Ws),
    forall(member(W, Ws),
           ( atomic_list_concat(W, ' ', T),
             vclb2_tokens:tokenize(T, W2),
             W2 == W )).

sample_value(number, 3).
sample_value(number, -2).
sample_value(number, 2.5).
sample_value(list, []).
sample_value(list, [1, 2, 3]).
sample_value(list, [a, 4]).
sample_value(value, word).
sample_value(value, 7).
sample_value(value, [1]).
sample_value(value, f(x, 'Y z')).
sample_value(value, [a-1, "s", g([])]).
sample_value(value, "str").
sample_value(value, 'Bob Smith').
sample_value(value, -(1)).
sample_value(value, 'Capital').
sample_value(value, '7').
sample_value(list, [[1, 2], f(a), 'x y']).
sample_value(text, 'sort 3 1 2').

lang_key(K) :- member(K, [lt, da, tot, gr, cl, ec, si, cb, an]).

prop(t3_round_trip) :-
    forall(( lang_key(K),
             test_lang(K, L),
             vclb2_lang:lang_cards(L, Cards),
             member(card(Id, _, Types, _), Cards),
             maplist(sample_value, Types, Values) ),
           ( vclb2_cards:command_term(Id, Values, C),
             vclb2_cards:render_command(Cards, C, Text),
             vclb2_parse:parse_command(Cards, Text, Back),
             Back == C )).

prop(t3_examples_parse) :-
    forall(( lang_key(K), test_lang(K, L), language_examples(L, Es), member(E, Es) ),
           ( vclb2_lang:lang_cards(L, Cards),
             vclb2_parse:parse_command(Cards, E, _) )).

sample_command(set_input(numbers, [1, 2])).
sample_command(set_input(numbers, nope)).
sample_command(set_input(minimum, 3)).
sample_command(set_input(minimum, [3])).
sample_command(set_input(nobody, 1)).
sample_command(run).
sample_command(show_result).
sample_command(history).
sample_command(commands).
sample_command(help).
sample_command(reset).
sample_command(quit).
sample_command(chat(preview, 'sort 1 2 below 2')).
sample_command(chat(explain, 'sort 1 2')).
sample_command(chat(sideways, 'x')).
sample_command(fly).

sample_state(S) :- initial_state(S).
sample_state(state([numbers-[1, 5, 9]], none, [set_input(numbers, [1, 5, 9])])).
sample_state(state([numbers-[1, 5, 9], minimum-4], [5, 9],
                   [set_input(numbers, [1, 5, 9]), set_input(minimum, 4), run])).
sample_state(state([numbers-[x], minimum-1], none, [])).

prop(t4_error_keeps_state) :-
    test_lang(lt, L),
    forall(( sample_state(S0), sample_command(C),
             vclb2_run:execute(L, S0, C, S, R), R = error(_) ),
           S == S0).

prop(t5_history_grows) :-
    test_lang(lt, L),
    forall(( sample_state(S0), sample_command(C), C \== reset, C \= chat(run, _),
             vclb2_run:execute(L, S0, C, S, _) ),
           ( S0 = state(_, _, H0), S = state(_, _, H), append(H0, _, H) )).

prop(t6_execute_total_det) :-
    forall(( lang_key(K), test_lang(K, L), sample_state(S0), sample_command(C) ),
           ( findall(S-R, vclb2_run:execute(L, S0, C, S, R), All),
             All = [_] )).

chat_sample('Sort 8,2,5,1 but remove numbers below 3.').
chat_sample('').
chat_sample('below below 2 2').
chat_sample('nothing numeric here').
chat_sample('1 2 3 minimum').

prop(t7_chat_ends_run_show) :-
    forall(( member(Ins, [[numbers, minimum], [items], [], [name], [numbers, min, max]]),
             chat_sample(T) ),
           ( vclb2_chat:translate(Ins, T, Cs),
             append(_, [run, show_result], Cs) )).

prop(t8_ranking_sorted) :-
    fixture(F),
    vclb2_scan:read_clauses(F, Cs),
    vclb2_scan:rank_clauses(Cs, Ranked),
    maplist(score_of(Cs), Ranked, Scores),
    msort(Scores, Ascending),
    reverse(Ascending, Descending),
    Scores == Descending,
    length(Ranked, N),
    sort(Ranked, Set),
    length(Set, N).

score_of(Cs, PI, Score) :-
    maplist(vclb2_scan:clause_entry, Cs, Entries),
    vclb2_scan:pi_score(PI, Entries, Score).
