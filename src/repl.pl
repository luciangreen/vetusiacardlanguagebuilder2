:- module(vclb2_repl, [
    language_repl/1,
    show_result/1
]).

/** <module> REPL

    list_tools> load numbers [8,2,5,1]
    set numbers = [8,2,5,1]
    list_tools> set minimum 3
    set minimum = 3
    list_tools> prepare numbers
    = [5,8]
*/

:- use_module(library(lists)).
:- use_module(lang).
:- use_module(state).
:- use_module(run).

%!  language_repl(+Lang) is det.
language_repl(Lang) :-
    lang_name(Lang, Name),
    format('~w: type "commands" to see the cards, "help" for docs, "quit" to leave.~n', [Name]),
    initial_state(S),
    repl_loop(Lang, S).

repl_loop(Lang, S0) :-
    lang_name(Lang, Name),
    format('~w> ', [Name]),
    flush_output,
    read_line_to_string(user_input, Line),
    (   Line == end_of_file
    ->  nl
    ;   normalize_space(atom(Text), Line),
        (   Text == ''
        ->  repl_loop(Lang, S0)
        ;   run_text(Lang, S0, Text, S, Result),
            show_result(Result),
            (   Result == ok(quit)
            ->  true
            ;   repl_loop(Lang, S)
            )
        )
    ).

%!  show_result(+Result) is det.
show_result(ok(lines(Lines))) :- !, forall(member(L, Lines), format('  ~w~n', [L])).
show_result(ok(text(Text))) :- !, format('~w~n', [Text]).
show_result(ok(results(Rs))) :- !, forall(member(R, Rs), show_result(R)).
show_result(ok(set(N, V))) :- !, format('set ~w = ~w~n', [N, V]).
show_result(ok(quit)) :- !, format('Bye.~n').
show_result(ok(reset)) :- !, format('State reset.~n').
show_result(ok(V)) :- !, format('= ~w~n', [V]).
show_result(error(usage(Syntax))) :- !, format('Usage: ~w~n', [Syntax]).
show_result(error(unknown(Text))) :- !,
    format('Unknown command: ~w (type "commands")~n', [Text]).
show_result(error(missing(Names))) :- !,
    atomic_list_concat(Names, ', ', T),
    format('Load these first: ~w~n', [T]).
show_result(error(E)) :- format('Error: ~w~n', [E]).
