:- module(vclb2_values, [
    parse_number/2,
    parse_list/2,
    parse_value/3,
    value_ok/2,
    render_value/2,
    trim_codes/2,
    split_codes/3
]).

/** <module> Argument values

A small, fixed value syntax so that reading and writing agree exactly
(PROOFS.md, T2 and T3):

    number  ::= ["-"] digit+ ["." digit+]
    list    ::= "[" "]" | "[" element ("," element)* "]"
    element ::= number | any text without [ ] " ,

Codes: 45 '-', 46 '.', 44 ',', 91 '[', 93 ']', 34 '"'.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).

%!  parse_number(+Text, -Number) is semidet.
parse_number(Text, Number) :-
    atom_codes(Text, Codes),
    number_syntax(Codes),
    number_codes(Number, Codes).

number_syntax([45|Cs]) :- !, unsigned_syntax(Cs).
number_syntax(Cs) :- unsigned_syntax(Cs).

unsigned_syntax(Cs) :-
    digits1(Cs, Rest),
    (   Rest == []
    ->  true
    ;   Rest = [46|Fraction],
        digits1(Fraction, [])
    ).

digits1([C|Cs], Rest) :- digit(C), digits0(Cs, Rest).

digits0([C|Cs], Rest) :- digit(C), !, digits0(Cs, Rest).
digits0(Rest, Rest).

digit(C) :- C >= 48, C =< 57.

%!  parse_list(+Text, -List) is semidet.
parse_list(Text, List) :-
    atom_codes(Text, Codes),
    Codes = [91|Rest],
    append(Inner, [93], Rest),
    !,
    \+ memberchk(91, Inner),
    \+ memberchk(93, Inner),
    trim_codes(Inner, Trimmed),
    (   Trimmed == []
    ->  List = []
    ;   split_codes(Trimmed, 44, Parts),
        maplist(list_element, Parts, List)
    ).

list_element(Codes, Value) :-
    trim_codes(Codes, Trimmed),
    Trimmed \== [],
    \+ memberchk(34, Trimmed),
    atom_codes(Atom, Trimmed),
    (   parse_number(Atom, Number)
    ->  Value = Number
    ;   Value = Atom
    ).

%!  parse_value(+Type, +Text, -Value) is semidet.
parse_value(number, Text, Value) :- parse_number(Text, Value).
parse_value(list, Text, Value) :- parse_list(Text, Value).
parse_value(text, Text, Text).
parse_value(value, Text, Value) :-
    (   parse_number(Text, N) -> Value = N
    ;   parse_list(Text, L)   -> Value = L
    ;   Value = Text
    ).

%!  value_ok(+Type, +Value) is semidet.
value_ok(number, V) :- number(V).
value_ok(list, V) :- is_list(V).
value_ok(text, V) :- atom(V).
value_ok(value, _).

%!  render_value(+Value, -Atom) is det.
%
%   [8,2,5,1] is written without spaces, so it is one token again.
render_value(V, A) :-
    is_list(V),
    !,
    maplist(render_value, V, As),
    atomic_list_concat(As, ',', Inner),
    atomic_list_concat(['[', Inner, ']'], A).
render_value(V, A) :-
    format(atom(A), '~w', [V]).

%!  trim_codes(+Codes, -Trimmed) is det.
trim_codes(Codes, Trimmed) :-
    drop_space(Codes, C1),
    reverse(C1, R1),
    drop_space(R1, R2),
    reverse(R2, Trimmed).

drop_space([C|Cs], R) :- space_code(C), !, drop_space(Cs, R).
drop_space(R, R).

space_code(32).
space_code(9).
space_code(10).
space_code(13).

%!  split_codes(+Codes, +Separator, -Parts) is det.
split_codes(Codes, Sep, [Part|Parts]) :-
    (   append(Part, [Sep|Rest], Codes)
    ->  split_codes(Rest, Sep, Parts)
    ;   Part = Codes,
        Parts = []
    ).
