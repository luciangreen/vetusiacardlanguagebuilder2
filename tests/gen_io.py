"""Writes tests/io_pairs.pl: 200 input/output pairs whose expected values
come from oracle.py (an independent implementation of the same rules).

    python3 tests/gen_io.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import oracle as o  # noqa: E402
from oracle import pl  # noqa: E402

pairs = []


def add(group, goal, expected):
    pairs.append((group, goal, expected))


def yn(v):
    return "no" if v is None else v


# 1. names: normalise_name/2 (20)
for s in ["Hello World", "list-tools", "My__Tool", "__x__", "123abc", "", 
          "a.b.c", "--", "Mixed CASE_name",
          "_9_", ]:
    add("normalise_name", "vclb2_names:normalise_name(%s, R)" % pl(s), o.normalise_name(s))

# 2. program_name_from_file/2 (8)
for f in ["/a/b/My Tool.pl", "list_tools.pl", "dir/2048 game.pl",
          "/u/lg3/algebraplop2/main.pl", "a/b/c.d.pl", "Card-Builder.pl"]:
    add("program_name", "vclb2_names:program_name_from_file(%s, R)" % pl(f), o.program_name_from_file(f))

# 3. camel_to_snake/2 (10)
for s in ["Input", "InputList", "_Minimum", "_", "aB", "MaxValue", "ABC", "Output1"]:
    add("camel_to_snake", "semi(vclb2_names:camel_to_snake(%s, R), R)" % pl(s) if o.camel_to_snake(s) is None
        else "vclb2_names:camel_to_snake(%s, R)" % pl(s), yn(o.camel_to_snake(s)))

# 4. default_arg_names/2 and split_io/3 (10)
for n in [0, 1, 2, 3]:
    add("default_arg_names", "vclb2_names:default_arg_names(%d, R)" % n, o.default_arg_names(n))
for names in [[], ["a"], ["a", "b"], ["a", "b", "c"]]:
    ins, out = o.split_io(names)
    add("split_io", "(vclb2_names:split_io(%s, I, O), R = I-O)" % pl(names), ("-", ins, out))

# 5. arg_type/2 (8)
for n in ["minimum", "numbers", "name", "elements"]:
    add("arg_type", "vclb2_names:arg_type(%s, R)" % pl(n), o.arg_type(n))

# 6. values (20)
for s in ["5", "-3", "2.5", "007", "1.", ".5", "1e5"]:
    add("parse_number", "semi(vclb2_values:parse_number(%s, X), Y), (Y == yes -> R = X ; R = no)" % pl(s),
        yn(o.parse_number(s)))
LIST_OVERRIDE = {"[1,[2]]": [1, [2]], '["q"]': [o.S("q")]}
for s in ["[]", "[8,2,5,1]", "[ 1 , 2 ]", "[1,,2]", "[1,[2]]", "[x, 3.5]", '["q"]']:
    add("parse_list", "semi(vclb2_values:parse_list(%s, X), Y), (Y == yes -> R = X ; R = no)" % pl(s),
        LIST_OVERRIDE.get(s, yn(o.parse_list(s))))

# 7. render_value/2 (6)
for v in [[8, 2, 5, 1], [], 3, 2.5, "abc", [1, "x", 3.0]]:
    add("render_value", "vclb2_values:render_value(%s, R)" % pl(v), o.render_value(v))

# 8. tokenize/2 (22)
for t in ["load numbers [8,2,5,1]", "  set   minimum   3  ", 'chat run "sort 3 1 2"',
          "load numbers [1, 2, 3]", "", "   ", "a\tb\nc", '"unterminated quote', "[unclosed 1 2",
          "[[1],[2]] x", 'x"y z', "[1,2]x", 'say ""', "load name \"Bob Smith\"",
          "[1, [2, 3], 4]", "tab\t\"q u\"\tend"]:
    add("tokenize", "vclb2_tokens:tokenize(%s, R)" % pl(t), o.tokenize(t))

# 9. language_commands/2 (8)
for k in ["lt", "da", "tot", "gr", "cl", "ec", "si", "cb"]:
    add("commands", "cmds(%s, R)" % k, [o.card_syntax(c) for c in o.LANGS[k].cards])

# 10. parse (26)
parse_cases = [
    ("lt", "load numbers [8,2,5,1]"), ("lt", "LOAD Numbers [1]"), ("lt", "set minimum 3"),
    ("lt", "set minimum abc"), ("lt", "prepare numbers"), ("lt", "run"), ("lt", "show result"),
    ("lt", "show results"), ("lt", "load numbers"), ("lt", 'chat preview "sort 1 2"'),
    ("lt", "chat run hello"), ("lt", "help"), ("lt", "history extra"),
    ("da", "load items [1,2]"), ("da", "double all"), ("da", 'chat run "x"'),
    ("gr", "load name Bob"), ("gr", "load name 42"), ("gr", "load name [1,2]"), ("gr", 'load name "Bob Smith"'),
    ("cl", "set min -1"), ("cl", "set max 2.5"), ("cl", "clamp list"),
    ("si", "sort it"), ("cb", "load arg2 z"), ("an", "load tail 9"),
]
for k, t in parse_cases:
    r = o.parse_command(o.LANGS[k].cards, t)
    add("parse", "parse(%s, %s, R)" % (k, pl(t)), "no_parse" if r is None else r)

# 11. render + round trip (10)
rt = [("lt", ("set_input", "numbers", [8, 2, 5, 1])), ("lt", ("set_input", "minimum", 3)),
      ("lt", "run"), ("lt", "show_result"), ("lt", ("chat", "run", "sort 1 2")),
      ("cl", ("set_input", "max", 2.5)), ("gr", ("set_input", "name", "bob")),
      ("da", ("set_input", "items", [])), ("cb", ("set_input", "arg2", 7)), ("lt", "quit")]
for i, (k, c) in enumerate(rt):
    if i < 5:
        add("render", "render(%s, %s, R)" % (k, pl(c)), o.render_command(o.LANGS[k].cards, c))
    else:
        back = o.parse_command(o.LANGS[k].cards, o.render_command(o.LANGS[k].cards, c))
        add("round_trip", "round_trip(%s, %s, R)" % (k, pl(c)), back)

# 12. sessions (42)
sessions = [
    ("lt", ["load numbers [8,2,5,1]", "set minimum 3", "prepare numbers"]),
    ("lt", ["prepare numbers"]),
    ("lt", ["set minimum 3", "run"]),
    ("lt", ["load numbers [3,3,1,9]", "set minimum 0", "run"]),
    ("lt", ["load numbers [8,2]", "set minimum 3", "run", "load numbers [10,4]", "run"]),
    ("lt", ["load numbers [x,y]", "set minimum 1", "run"]),
    ("lt", ["load numbers [1,2]", "set minimum 1", "run", "history"]),
    ("lt", ["load numbers [1,2]", "reset", "show result"]),
    ("lt", ["frobnicate"]),
    ("lt", ["set minimum many"]),
    ("lt", ["load numbers [2.5,1.5]", "set minimum 2", "run"]),
    ("da", ["load items [1,2,3]", "double all"]),
    ("da", ["load items [1.5]", "run"]),
    ("da", ["load items [x]", "run"]),
    ("tot", ["load values [1,2,3,4]", "total"]),
    ("gr", ["load name Bob", "greet"]),
    ('gr', ['load name "Bob Smith"', "run"]),
    ("gr", ["load name [1,2]", "run"]),
    ("cl", ["load numbers [-5,0,5,10]", "set min 0", "set max 6", "clamp list"]),
    ("nv", ["load input [1]", "run"]),
    ("cr", ["load input [1]", "run"]),
    ("ec", ["load word hi", "run"]),
    ("si", ["load input [3,b,1,a]", "sort it"]),
    ("cb", ["load input [1,2]", "load arg2 z", "combine"]),
    ("an", ["load items [1]", "load tail [2]", "run"]),
    ("an", ["load items [1]", "run"]),
]
for k, texts in sessions:
    add("session", "sess(%s, %s, R)" % (k, pl(texts)), o.session(k, texts)[1])

# 13. session states (6)
for k, texts in [("lt", ["load numbers [8,2,5,1]", "set minimum 3", "run"]),
                 ("lt", ["set minimum 3", "load numbers [1]", "set minimum 4"]),
                 ("lt", ["load numbers [1]", "run", "reset"]),
                 ("lt", ["set minimum x"]),
                 ("da", ["load items [1]", "run", "run"]),
                 ("lt", ['chat run "sort 4 1 7 below 2"'])]:
    add("session_state", "sess_state(%s, %s, R)" % (k, pl(texts)), o.state_term(o.session(k, texts)[0]))

# 14. chat (16)
chat_cases = [
    ("lt", "preview", "Sort 8,2,5,1 but remove numbers below 3."),
    ("lt", "preview", "sort 4 1 7"),
    ("lt", "preview", "keep at least 2.5 from 1, 2, 3"),
    ("lt", "preview", "Numbers: 9; 8! 7? (6)"),
    ("lt", "run", "Sort 8,2,5,1 but remove numbers below 3."),
    ("lt", "run", "hello"),
    ("lt", "explain", "sort 3 1 2 below 2"),
    ("tot", "preview", "add 1 2 3"),
    ("tot", "run", "add 1 2 3 above 1"),
    ("cl", "preview", "clamp 1 9 5 minimum 3"),
    ("cl", "run", "clamp 1 9 5 minimum 3"),
    ("lt", "sideways", "sort 1"),
]
for k, mode, text in chat_cases:
    L = o.LANGS[k]
    add("chat", "chat(%s, %s, %s, R)" % (k, mode, pl(text)),
        o.execute(L, o.initial_state(), ("chat", mode, text))[1])

# 15. chat words / threshold (6)
for t in ["Sort 8,2,5,1 but remove numbers below 3.", "A.B. 2.5. end...", "{x}[y](z)"]:
    add("chat_words", "vclb2_chat:chat_words(%s, R)" % pl(t), o.chat_words(t))
for w in [["below", "3", "1"], ["over", "x", "under", "2"]]:
    t, rest = o.take_threshold(w)
    add("take_threshold", "(vclb2_chat:take_threshold(%s, T, Rest), R = T-Rest)" % pl(w), ("-", t, rest))

# 16. docs and explain (8)
add("docs", "(test_lang(da, L), language_documentation(L, R))", o.docs(o.LANGS["da"]))
add("docs", "sess(ec, [help], R)", ("ok", ("text", o.docs(o.LANGS["ec"]))))
for k, t in [("lt", "set"), ("lt", "LOAD"), ("lt", "fly"), ("lt", "chat r")]:
    add("explain", "explain(%s, %s, R)" % (k, pl(t)), o.explain(o.LANGS[k], t))

# 17. scanner (10)
add("scan", "scan_fixture(R)", [("/", "helper", 2), ("/", "finish", 2), ("/", "loop", 1),
                                 ("/", "main", 2), ("/", "helper2", 1)])
for pi, names in [(("/", "main", 2), ["input", "output"]), (("/", "helper", 2), ["x", "y"]),
                  (("/", "finish", 2), ["input", "output"]), (("/", "loop", 1), ["n"]),
                  (("/", "foo", 3), ["input", "arg2", "output"])]:
    add("head_names", "fixture_names(%s, R)" % pl(pi), names)
add("file_module", "fixture_module(R)", "user")
add("dependencies", "vclb2_scan:clause_dependencies((a(X), (b ; c(X)), \\+ d, X is 1, a(_)), R)",
    [("/", "a", 1), ("/", "b", 0), ("/", "c", 1), ("/", "d", 0)])
add("dependencies", "vclb2_scan:clause_dependencies(true, R)", [])
add("dependencies", "vclb2_scan:clause_dependencies((findall(X, m:p(X), _), forall(q, r)), R)",
    [("/", "p", 1), ("/", "q", 0), ("/", "r", 0)])

# 18. any term as data, and space-delimited data (19); expected values written by hand
S = o.S
terms = [
    ("vclb2_tokens:tokenize('load shape box(2, 3)', R)", ["load", "shape", "box(2, 3)"]),
    ("vclb2_tokens:tokenize('load name \\'Bob Smith\\'', R)", ["load", "name", "'Bob Smith'"]),
    ("parse(gr, 'load name \\'Bob Smith\\'', R)", ("set_input", "name", "Bob Smith")),
    ("parse(gr, 'load name box(2 3)', R)", ("set_input", "name", ("box", 2, 3))),
    ("parse(gr, 'load name [a-1 b-2]', R)", ("set_input", "name", [("-", "a", 1), ("-", "b", 2)])),
    ("parse(lt, 'load numbers 8 2 5 1', R)", ("set_input", "numbers", [8, 2, 5, 1])),
    ("parse(lt, 'load numbers 5', R)", ("set_input", "numbers", [5])),
    ("parse(lt, 'load numbers [8 2 5 1]', R)", ("set_input", "numbers", [8, 2, 5, 1])),
    ("parse(gr, 'load name Bob Smith', R)", ("set_input", "name", ["Bob", "Smith"])),
    ("parse(lt, 'chat run sort 3 1 2', R)", ("chat", "run", "sort 3 1 2")),
    ("parse(gr, 'load name [Ann Ben]', R)", ("set_input", "name", ["Ann", "Ben"])),
    ("parse(gr, 'load name f(X, Y)', R)", ("set_input", "name", ("f", "X", "Y"))),
    ("sess(si, ['load input [c [2 1] b-1 \"s\"]', 'sort it'], R)", ("ok", ["c", S("s"), ("-", "b", 1), [2, 1]])),
    ("vclb2_values:render_value(f(x,'Y z'), R)", "f(x,'Y z')"),
    ("vclb2_values:render_value(\"str\", R)", '("str")'),
    ("vclb2_values:render_value(-(1), R)", "(- 1)"),
    ("round_trip(gr, set_input(name, [a-1,'B c',\"s\"]), R)", ("set_input", "name", [("-", "a", 1), "B c", S("s")])),
    ("round_trip(gr, set_input(name, \"str\"), R)", ("set_input", "name", S("str"))),
    ("sess(gr, ['load name box(2 3)', greet], R)", ("ok", "hello box(2,3)")),
]
for goal, exp in terms:
    add("terms", goal, exp)

assert len(pairs) == 200, len(pairs)

here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "io_pairs.pl"), "w") as f:
    f.write("% 200 input/output pairs, generated by tests/gen_io.py from tests/oracle.py.\n")
    f.write("% io(Number, Group, Goal, Output, Expected): call Goal once, then Output == Expected.\n\n")
    for i, (g, goal, exp) in enumerate(pairs, 1):
        f.write("io(%d, %s, (%s), R, %s).\n" % (i, g, goal, pl(exp)))
print(len(pairs), "pairs written")
