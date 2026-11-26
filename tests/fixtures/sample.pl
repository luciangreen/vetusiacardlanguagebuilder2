% Fixture for the scanner tests.

main(Input, Output) :- helper(Input, Middle), finish(Middle, Output).

helper(X, Y) :- Y is X + 1.

helper2(X) :- helper(X, _).

finish(X, X).
finish(X, Y) :- helper(X, Y).

loop(N) :- N > 0, M is N - 1, loop(M).
