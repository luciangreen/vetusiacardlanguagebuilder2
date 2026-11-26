:- module(vclb2_parse, [
    parse_command/3,
    usage_hint/3
]).

/** <module> Parser

A line matches a card when its first tokens are the card's words
(any case) and the remaining tokens are exactly the card's arguments,
each read by its type.  The first matching card wins.
*/

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(tokens).
:- use_module(values).
:- use_module(cards).

%!  parse_command(+Cards, +Text, -Command) is semidet.
%
%   Exact reading first (one token per argument, the form commands are
%   written in); then, for every card in order, space-delimited data:
%   the last argument takes all the remaining tokens -
%       list   load numbers 8 2 5 1     gives [8,2,5,1]   (and 5 gives [5])
%       value  load name Bob Smith      gives ['Bob','Smith']
%       text   chat run sort 3 1 2      gives 'sort 3 1 2'
parse_command(Cards, Text, Command) :-
    tokenize(Text, Tokens),
    maplist(downcase_atom, Tokens, Lower),
    (   member(card(Id, Words, Types, _), Cards),
        words_prefix(Words, Lower, Tokens, ArgTokens),
        same_length(Types, ArgTokens),
        maplist(parse_value, Types, ArgTokens, Values)
    ->  true
    ;   member(card(Id, Words, Types, _), Cards),
        words_prefix(Words, Lower, Tokens, ArgTokens),
        spaced_values(Types, ArgTokens, Values)
    ->  true
    ),
    command_term(Id, Values, Command).

%   spaced_values(+Types, +Tokens, -Values): the last argument takes the rest
spaced_values(Types, Tokens, Values) :-
    Types \== [],
    append(FirstTypes, [Last], Types),
    length(FirstTypes, N),
    length(FirstTokens, N),
    append(FirstTokens, Rest, Tokens),
    Rest \== [],
    maplist(parse_value, FirstTypes, FirstTokens, FirstValues),
    rest_value(Last, Rest, V),
    append(FirstValues, [V], Values).

rest_value(text, Rest, V) :- !, atomic_list_concat(Rest, ' ', V).
rest_value(list, [T], V) :- !, element_value(T, E), V = [E].
rest_value(Type, Rest, V) :-
    memberchk(Type, [list, value]),
    Rest = [_, _|_],
    maplist(element_value, Rest, V).

%!  usage_hint(+Cards, +Text, -Syntax) is semidet.
%
%   When no card matches, the first card with arguments whose words
%   start the line is shown as the usage, e.g. "set minimum abc" gives
%   'set minimum <number>'.
usage_hint(Cards, Text, Syntax) :-
    tokenize(Text, Tokens),
    maplist(downcase_atom, Tokens, Lower),
    member(Card, Cards),
    Card = card(_, Words, Types, _),
    Types \== [],
    words_prefix(Words, Lower, Tokens, _),
    !,
    card_syntax(Card, Syntax).

%   words_prefix(+Words, +LowerTokens, +Tokens, -Rest)
%   Rest are the original-case tokens after the card's words.
words_prefix(Words, Lower, Tokens, Rest) :-
    maplist(downcase_atom, Words, LowerWords),
    length(LowerWords, N),
    length(Prefix, N),
    append(Prefix, _, Lower),
    Prefix == LowerWords,
    length(Skip, N),
    append(Skip, Rest, Tokens).
