:- module(vclb2_lang, [
    make_language/4,
    lang_name/2,
    lang_cards/2,
    lang_inputs/2,
    lang_description/2
]).

/** <module> The language term

    lang(Name, Module, Pred, ArgNames, Inputs, Output, Cards, Options)

Built once from an algorithm head.  The head's arguments may be
atoms naming the arguments, which is the intuitive way:

    make_language(list_tools, prepare_numbers(numbers, minimum, output), [chat(true)], L)

or variables, in which case arg_names(Names) or the default names
(input, arg2, ..., output) are used.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(names).
:- use_module(cards).

:- meta_predicate make_language(+, :, +, -).

%!  make_language(+Name, :Algorithm, +Options, -Lang) is det.
make_language(Name, Algorithm, Options,
              lang(Name, Module, Pred, ArgNames, Inputs, Output, Cards, Options)) :-
    algorithm_parts(Algorithm, Module, Head),
    must_be(callable, Head),
    Head =.. [Pred|Args],
    length(Args, Arity),
    (   memberchk(arg_names(Given), Options),
        length(Given, Arity)
    ->  ArgNames = Given
    ;   default_arg_names(Arity, Defaults),
        maplist(pick_name, Args, Defaults, ArgNames)
    ),
    split_io(ArgNames, Inputs, Output),
    build_cards(Pred, Inputs, Options, Cards).

%   algorithm_parts(+Algorithm, -Module, -Head): M:Head, or Head in user
algorithm_parts(Alg, M, H) :- nonvar(Alg), Alg = M0:H0, !, ( var(H0) -> M = M0, H = H0 ; H0 = _:_ -> algorithm_parts(H0, M, H) ; M = M0, H = H0 ).
algorithm_parts(H, user, H).

pick_name(A, _, A) :- atom(A), !.
pick_name(_, D, D).

lang_name(lang(N, _, _, _, _, _, _, _), N).
lang_cards(lang(_, _, _, _, _, _, C, _), C).
lang_inputs(lang(_, _, _, _, I, _, _, _), I).
lang_description(lang(_, _, _, _, _, _, _, O), D) :-
    (   memberchk(description(D0), O)
    ->  D = D0
    ;   D = 'Generated language'
    ).
