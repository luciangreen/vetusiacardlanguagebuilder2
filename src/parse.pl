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
parse_command(Cards, Text, Command) :-
    tokenize(Text, Tokens),
    maplist(downcase_atom, Tokens, Lower),
    member(card(Id, Words, Types, _), Cards),
    words_prefix(Words, Lower, Tokens, ArgTokens),
    same_length(Types, ArgTokens),
    maplist(parse_value, Types, ArgTokens, Values),
    !,
    command_term(Id, Values, Command).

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
