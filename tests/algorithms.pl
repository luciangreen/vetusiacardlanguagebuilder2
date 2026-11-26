% Algorithms the tests turn into card languages (loaded into user).

prepare_numbers(Input, Minimum, Output) :-
    include(at_least(Minimum), Input, Filtered),
    sort(Filtered, Output).

at_least(Minimum, Value) :- Value >= Minimum.

double_all(Items, Output) :- maplist(double, Items, Output).
double(X, Y) :- Y is X * 2.

total(Values, Output) :- sum_list(Values, Output).

greet(Name, Output) :- format(atom(Output), 'hello ~w', [Name]).

clamp_list(Numbers, Min, Max, Output) :- maplist(clamp(Min, Max), Numbers, Output).
clamp(Min, Max, X, Y) :- Y is max(Min, min(Max, X)).

never(_Input, _Output) :- fail.

crash(_Input, _Output) :- throw(boom).

echo(_Word).

sort_it(Input, Output) :- msort(Input, Output).

combine(Input, Extra, Output) :- append(Input, [Extra], Output).

%   test_lang(+Key, -Lang): the languages used by io_pairs.pl
test_lang(lt, L) :- make_language(list_tools, prepare_numbers(numbers, minimum, output),
                                  [chat(true), description('List tools')], L).
test_lang(da, L) :- make_language(doubler, double_all(items, output), [], L).
test_lang(tot, L) :- make_language(totals, total(values, output), [chat(true)], L).
test_lang(gr, L) :- make_language(greeter, greet(name, output), [], L).
test_lang(cl, L) :- make_language(clamper, clamp_list(numbers, min, max, output), [chat(true)], L).
test_lang(nv, L) :- make_language(never, never(input, output), [], L).
test_lang(cr, L) :- make_language(crash, crash(input, output), [], L).
test_lang(ec, L) :- make_language(echo, echo(word), [], L).
test_lang(si, L) :- make_language(sorter, sort_it(_, _), [], L).
test_lang(cb, L) :- make_language(combiner, combine(_, _, _), [], L).
test_lang(an, L) :- make_language(named, combine(_, _, _), [arg_names([items, tail, output])], L).

%   Helpers used by the I/O pairs.
cmds(Key, Syntaxes) :- test_lang(Key, L), language_commands(L, Syntaxes).
sess(Key, Texts, Result) :- test_lang(Key, L), session(L, Texts, Result).
sess_state(Key, Texts, State) :- test_lang(Key, L), session(L, Texts, State, _).
parse(Key, Text, Command) :-
    test_lang(Key, L), vclb2_lang:lang_cards(L, Cards),
    (   vclb2_parse:parse_command(Cards, Text, C) -> Command = C ; Command = no_parse ).
render(Key, Command, Text) :-
    test_lang(Key, L), vclb2_lang:lang_cards(L, Cards),
    vclb2_cards:render_command(Cards, Command, Text).
round_trip(Key, Command, Back) :-
    render(Key, Command, Text), parse(Key, Text, Back).
chat(Key, Mode, Text, Result) :- test_lang(Key, L), chat_to_commands(L, Mode, Text, Result).
explain(Key, Text, E) :- test_lang(Key, L), explain_language_command(L, Text, E).
semi(Goal, Result) :- ( call(Goal) -> Result = yes ; Result = no ).

:- prolog_load_context(directory, D), assertz(test_dir(D)).
fixture(File) :-
    test_dir(D),
    member(Rel, ['/fixtures/sample.pl', '/tests/fixtures/sample.pl']),
    atom_concat(D, Rel, File),
    exists_file(File),
    !.
scan_fixture(Ranked) :- fixture(F), vclb2_scan:scan_file(F, Ranked).
fixture_names(PI, Names) :- fixture(F), vclb2_scan:read_clauses(F, Cs), vclb2_scan:head_arg_names(Cs, PI, Names).
fixture_module(M) :- fixture(F), vclb2_scan:file_module(F, M).
