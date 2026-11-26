:- module(vclb2_values, [
    parse_number/2,
    parse_list/2,
    parse_value/3,
    data_term/2,
    element_value/2,
    plain_word/1,
    value_ok/2,
    render_value/2,
    trim_codes/2,
    split_codes/3
]).

/** <module> Argument values

Any Prolog term can be a value, written as Prolog writes it, and the
items of a list or a compound's arguments can also be separated by
spaces:

    load numbers [8,2,5,1]          load numbers [8 2 5 1]
    load pairs [a-1, b-2]           load pairs [a-1 b-2]
    load shape box(2, 3)            load shape box(2 3)
    load name 'Bob Smith'           load name Bob

A capitalised word is data, not a variable: [Ann Ben] is ['Ann','Ben'].
Reading and writing agree exactly (PROOFS.md, T2 and T3).

    number  ::= ["-"] digit+ ["." digit+]
    word    ::= letters, digits and _ only (an atom, or a number)
    term    ::= any Prolog term text, with spaces allowed between items

Codes: 45 '-', 46 '.', 44 ',', 91 '[', 93 ']', 40 '(', 41 ')', 123 '{',
125 '}', 34 '"', 39 \', 96 '`', 92 '\\', 124 '|'.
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
%
%   A bracketed list, its items separated by commas or spaces.
parse_list(Text, List) :-
    atom_codes(Text, [91|_]),
    data_term(Text, List),
    is_list(List).

%!  data_term(+Text, -Term) is semidet.
%
%   Reads Text as a Prolog term.  If that fails, spaces between items
%   (inside brackets or parentheses) are read as commas.  Variables
%   become atoms of their names.
data_term(Text, Term) :-
    atom_codes(Text, Codes),
    (   read_codes(Codes, Term0)
    ->  Term = Term0
    ;   space_commas(Codes, Commas),
        Commas \== Codes,
        read_codes(Commas, Term)
    ).

read_codes(Codes, Term) :-
    string_codes(String, Codes),
    catch(term_string(Term, String, [variable_names(Names)]), _, fail),
    maplist(name_variable, Names).

name_variable(Name = Var) :- ( var(Var) -> Var = Name ; true ).

%   space_commas(+Codes, -Codes1): inside brackets, white space between
%   two items becomes a comma.
space_commas(Codes, Out) :-
    space_commas(Codes, 0, none, 0'x, Out).

%   space_commas(Codes, Depth, Quote, PrevNonSpace, Out)
space_commas([], _, _, _, []).
space_commas([C|Cs], D, Q, P, [C|Out]) :-
    Q \== none,
    !,
    (   C =:= 92, Cs = [C2|Cs2]
    ->  Out = [C2|Out2], space_commas(Cs2, D, Q, P, Out2)
    ;   C =:= Q
    ->  space_commas(Cs, D, none, C, Out)
    ;   space_commas(Cs, D, Q, P, Out)
    ).
space_commas([C|Cs], D, none, _, [C|Out]) :-
    quote_code(C),
    !,
    space_commas(Cs, D, C, C, Out).
space_commas([C|Cs], D, none, _, [C|Out]) :-
    open_code(C),
    !,
    D1 is D + 1,
    space_commas(Cs, D1, none, C, Out).
space_commas([C|Cs], D, none, _, [C|Out]) :-
    close_code(C),
    !,
    D1 is max(0, D - 1),
    space_commas(Cs, D1, none, C, Out).
space_commas([C|Cs], D, none, P, Out) :-
    space_code(C),
    D > 0,
    !,
    drop_space(Cs, Rest),
    (   Rest = [N|_],
        \+ memberchk(P, [44, 40, 91, 123, 124]),
        \+ memberchk(N, [44, 41, 93, 125, 124])
    ->  Out = [44|Out1]
    ;   Out = Out1
    ),
    space_commas(Rest, D, none, P, Out1).
space_commas([C|Cs], D, none, _, [C|Out]) :-
    space_commas(Cs, D, none, C, Out).

quote_code(34).
quote_code(39).
quote_code(96).
open_code(40).
open_code(91).
open_code(123).
close_code(41).
close_code(93).
close_code(125).

%!  plain_word(+Text) is semidet.
%
%   Letters, digits and _ only: read as it is, never as a variable.
plain_word(Text) :-
    atom_codes(Text, Codes),
    Codes \== [],
    forall(member(C, Codes), word_code(C)).

word_code(C) :- C >= 0'a, C =< 0'z, !.
word_code(C) :- C >= 0'A, C =< 0'Z, !.
word_code(C) :- C >= 0'0, C =< 0'9, !.
word_code(95).

%!  element_value(+Token, -Value) is det.
%
%   One space-delimited item: a number, a word, or a term.
element_value(Token, Value) :-
    (   parse_number(Token, N) -> Value = N
    ;   plain_word(Token)      -> Value = Token
    ;   data_term(Token, T)    -> Value = T
    ;   Value = Token
    ).

%!  parse_value(+Type, +Text, -Value) is semidet.
parse_value(number, Text, Value) :- parse_number(Text, Value).
parse_value(list, Text, Value) :- parse_list(Text, Value).
parse_value(text, Text, Text).
parse_value(value, Text, Value) :-
    element_value(Text, Value).

%!  value_ok(+Type, +Value) is semidet.
value_ok(number, V) :- number(V).
value_ok(list, V) :- is_list(V).
value_ok(text, V) :- atom(V).
value_ok(value, _).

%!  render_value(+Value, -Atom) is det.
%
%   The value as Prolog writes it (quoted where needed), one token: in
%   parentheses if it would start with a double quote or has a space
%   outside quotes and brackets.  [8,2,5,1] stays [8,2,5,1].
render_value(V, A) :-
    format(atom(A0), '~q', [V]),
    atom_codes(A0, Codes),
    (   ( Codes = [34|_] ; top_space(Codes) )
    ->  atomic_list_concat(['(', A0, ')'], A)
    ;   A = A0
    ).

%   top_space(+Codes): white space outside quotes and brackets
top_space(Codes) :- top_space(Codes, 0, none).

top_space([C|Cs], D, Q) :-
    (   Q \== none
    ->  (   C =:= 92, Cs = [_|Cs2] -> top_space(Cs2, D, Q)
        ;   C =:= Q -> top_space(Cs, D, none)
        ;   top_space(Cs, D, Q)
        )
    ;   quote_code(C) -> top_space(Cs, D, C)
    ;   open_code(C) -> D1 is D + 1, top_space(Cs, D1, none)
    ;   close_code(C) -> D1 is max(0, D - 1), top_space(Cs, D1, none)
    ;   space_code(C), D =:= 0 -> true
    ;   top_space(Cs, D, none)
    ).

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
