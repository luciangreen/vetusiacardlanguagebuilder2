% Test runner: 200 I/O pairs + the PROOFS.md property checks.
%
%   swipl -q tests/run_tests.pl
%
% Exits with status 0 when everything passes, 1 otherwise.

:- use_module('../vclb2').
:- ensure_loaded(algorithms).
:- ensure_loaded(io_pairs).
:- ensure_loaded(properties).

:- initialization(main, main).

main :-
    run_io(IOFailed, IOTotal),
    run_properties(PFailed, PTotal),
    IOPassed is IOTotal - IOFailed,
    PPassed is PTotal - PFailed,
    format('~nI/O pairs:  ~d/~d passed~n', [IOPassed, IOTotal]),
    format('Properties: ~d/~d passed~n', [PPassed, PTotal]),
    (   IOFailed + PFailed =:= 0
    ->  halt(0)
    ;   halt(1)
    ).

run_io(Failed, Total) :-
    findall(N, io(N, _, _, _, _), Ns),
    length(Ns, Total),
    findall(N, ( io(N, Group, Goal, Out, Expected),
                 \+ io_passes(N, Group, Goal, Out, Expected) ),
            Fs),
    length(Fs, Failed).

io_passes(N, Group, Goal, Out, Expected) :-
    (   catch(once(Goal), E, true)
    ->  (   nonvar(E)
        ->  format('FAIL io ~d (~w): exception ~q~n', [N, Group, E]),
            fail
        ;   Out == Expected
        ->  true
        ;   format('FAIL io ~d (~w):~n  expected ~q~n  got      ~q~n', [N, Group, Expected, Out]),
            fail
        )
    ;   format('FAIL io ~d (~w): goal failed~n', [N, Group]),
        fail
    ).

run_properties(Failed, Total) :-
    findall(P, property_name(P), Ps),
    length(Ps, Total),
    findall(P, ( member(P, Ps),
                 \+ catch(prop(P), _, fail),
                 format('FAIL property ~w~n', [P]) ),
            Fs),
    length(Fs, Failed).
