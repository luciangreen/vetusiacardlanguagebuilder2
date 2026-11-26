:- module(vclb2_chat, [
    chat_words/2,
    take_threshold/3,
    translate/3
]).

/** <module> Chat translation

A deterministic pattern matcher, not a language model.  A sentence
becomes:

    load <list input> [every number in the sentence]   (if any numbers)
    set <number input> N   (if "below N", "minimum N", "at least N", ...)
    run
    show result

The threshold number is not also put into the list.  The translation
is total: every sentence gives a command list ending in
[run, show_result] (PROOFS.md, T7).
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(names).
:- use_module(values).

%!  chat_words(+Text, -Words) is det.
%
%   Lowercase words; punctuation separates words; a word's trailing
%   full stops are dropped, so "3." is 3 but "2.5" stays 2.5.
chat_words(Text, Words) :-
    atom_codes(Text, Codes0),
    maplist(separator_to_space, Codes0, Codes),
    split_codes(Codes, 32, Parts0),
    maplist(drop_trailing_stops, Parts0, Parts1),
    exclude(==([]), Parts1, Parts),
    maplist(lower_word, Parts, Words).

separator_to_space(C, 32) :- separator(C), !.
separator_to_space(C, C).

%   space tab newline return , ; : ! ? ( ) [ ] { } "
separator(C) :- memberchk(C, [32, 9, 10, 13, 44, 59, 58, 33, 63, 40, 41, 91, 93, 123, 125, 34]).

drop_trailing_stops(Codes, Kept) :-
    reverse(Codes, R0),
    drop_stops(R0, R1),
    reverse(R1, Kept).

drop_stops([46|T], R) :- !, drop_stops(T, R).
drop_stops(R, R).

lower_word(Codes, Word) :-
    atom_codes(Atom, Codes),
    downcase_atom(Atom, Word).

%!  take_threshold(+Words, -Threshold, -Rest) is det.
%
%   Finds the first "<threshold word> <number>" pair, returns the
%   number (or none) and the words without that number.
take_threshold([], none, []).
take_threshold([K, W|Ws], T, [K|Ws]) :-
    threshold_word(K),
    parse_number(W, N),
    !,
    T = N.
take_threshold([W|Ws], T, [W|Rest]) :-
    take_threshold(Ws, T, Rest).

threshold_word(below).
threshold_word(under).
threshold_word(minimum).
threshold_word(min).
threshold_word(least).
threshold_word(above).
threshold_word(over).
threshold_word(threshold).
threshold_word(from).

%!  translate(+Inputs, +Text, -Commands) is det.
translate(Inputs, Text, Commands) :-
    chat_words(Text, Words),
    take_threshold(Words, Threshold, Rest),
    include(number_word, Rest, NumberWords),
    maplist(parse_number, NumberWords, Numbers),
    (   Numbers \== [],
        member(L, Inputs),
        arg_type(L, list)
    ->  Load = [set_input(L, Numbers)]
    ;   Load = []
    ),
    (   Threshold \== none,
        member(N, Inputs),
        arg_type(N, number)
    ->  Set = [set_input(N, Threshold)]
    ;   Set = []
    ),
    append([Load, Set, [run, show_result]], Commands).

number_word(W) :- parse_number(W, _).
