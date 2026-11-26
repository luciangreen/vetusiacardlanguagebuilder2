:- module(vclb2_names, [
    normalise_name/2,
    program_name_from_file/2,
    camel_to_snake/2,
    default_arg_names/2,
    split_io/3,
    name_words/2,
    arg_type/2,
    arg_verb/2
]).

/** <module> Names, words and argument roles

Everything a card is called comes from here, so the rules are kept in
one place and are pure (no side effects, no I/O).

Codes are written as numbers so the file reads the same in every
Prolog flag setting: 95 = '_', 97..122 = a..z, 65..90 = A..Z,
48..57 = 0..9.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).

%!  normalise_name(+Name0, -Name) is det.
%
%   Turns any atom into a program name: lowercase ASCII letters,
%   digits and single underscores, starting with a letter.
%
%   Proof (PROOFS.md, T1): every output code is in [a-z0-9_] by
%   name_code/2; collapse_underscores/2 removes "__"; trim_underscores/2
%   removes edge "_"; valid_start/2 makes the first code a letter.
normalise_name(Name0, Name) :-
    atom_codes(Name0, Codes0),
    maplist(name_code, Codes0, Codes1),
    collapse_underscores(Codes1, Codes2),
    trim_underscores(Codes2, Codes3),
    valid_start(Codes3, Codes),
    atom_codes(Name, Codes).

name_code(C, L) :- C >= 65, C =< 90, !, L is C + 32.
name_code(C, C) :- C >= 97, C =< 122, !.
name_code(C, C) :- C >= 48, C =< 57, !.
name_code(_, 95).

collapse_underscores([], []).
collapse_underscores([95, 95|T], R) :- !, collapse_underscores([95|T], R).
collapse_underscores([C|T], [C|R]) :- collapse_underscores(T, R).

trim_underscores(C0, C) :-
    drop_underscores(C0, C1),
    reverse(C1, R1),
    drop_underscores(R1, R2),
    reverse(R2, C).

drop_underscores([95|T], R) :- !, drop_underscores(T, R).
drop_underscores(C, C).

valid_start([], Codes) :- !, atom_codes(program, Codes).
valid_start([C|T], [C|T]) :- C >= 97, C =< 122, !.
valid_start(Cs, [112, 95|Cs]).          % "p_" before a leading digit

%!  program_name_from_file(+File, -Name) is det.
%
%   '/a/b/My Tool.pl' gives my_tool.
program_name_from_file(File, Name) :-
    file_base_name(File, Base),
    file_name_extension(Stem, _, Base),
    normalise_name(Stem, Name).

%!  camel_to_snake(+VarName, -Snake) is semidet.
%
%   'InputList' gives input_list, '_Minimum' gives minimum.  Fails for
%   a name made only of underscores.
camel_to_snake(Atom, Snake) :-
    atom_codes(Atom, Codes0),
    drop_underscores(Codes0, [C0|Cs]),
    lower_code(C0, L0),
    snake_rest(Cs, Rest),
    atom_codes(Snake, [L0|Rest]).

snake_rest([], []).
snake_rest([C|Cs], [95, L|R]) :- C >= 65, C =< 90, !, L is C + 32, snake_rest(Cs, R).
snake_rest([C|Cs], [C|R]) :- snake_rest(Cs, R).

lower_code(C, L) :- C >= 65, C =< 90, !, L is C + 32.
lower_code(C, C).

%!  default_arg_names(+Arity, -Names) is det.
%
%   0 -> [], 1 -> [input], 2 -> [input, output],
%   N -> [input, arg2, ..., arg(N-1), output].
default_arg_names(0, []) :- !.
default_arg_names(1, [input]) :- !.
default_arg_names(N, Names) :-
    N >= 2,
    Last is N - 1,
    findall(A, (between(2, Last, I), atom_concat(arg, I, A)), Middle),
    append([input|Middle], [output], Names).

%!  split_io(+Names, -Inputs, -Output) is det.
%
%   The last argument is the output when there are two or more.
split_io([], [], none) :- !.
split_io([X], [X], none) :- !.
split_io(Names, Inputs, Output) :-
    once(append(Inputs, [Output], Names)).

%!  name_words(+Name, -Words) is det.
%
%   prepare_numbers gives [prepare, numbers].
name_words(Name, Words) :-
    atomic_list_concat(Words, '_', Name).

%!  arg_type(+ArgName, -Type) is det.
%
%   number, list or value, guessed from the argument's name.
arg_type(Name, number) :-
    memberchk(Name, [minimum, maximum, min, max, threshold, limit, count,
                     n, size, length, number, amount]),
    !.
arg_type(Name, list) :-
    memberchk(Name, [input, numbers, items, list, values, xs, elements]),
    !.
arg_type(_, value).

%!  arg_verb(+Type, -Verb) is det.
%
%   Settings (numbers) are "set", data is "load".
arg_verb(number, set) :- !.
arg_verb(_, load).
