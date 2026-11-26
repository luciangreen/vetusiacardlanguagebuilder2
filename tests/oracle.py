"""Independent oracle for vetusiacardlanguagebuilder2.

A second, separately written implementation of the card-language rules
(in Python), used to compute the expected outputs of the 200 I/O pairs in
io_pairs.pl.  If the Prolog and this oracle ever disagree, run_tests.pl
reports the pair, so each expected value is checked by two programs.

    python3 tests/oracle.py > tests/io_pairs.pl

Terms: atom = str, number = int/float, list = list, compound = tuple
(functor, arg1, ...).
"""
import re

# ---------------------------------------------------------------- writer
OPS = {"is", "mod", "rem", "xor", "div", "rdiv", "dynamic", "discontiguous",
       "initialization", "meta_predicate", "module_transparent", "multifile",
       "public", "thread_local", "table", "as", "volatile"}


def q(a):
    if re.fullmatch(r"[a-z][a-zA-Z0-9_]*", a) and a not in OPS:
        return a
    return "'" + a.replace("\\", "\\\\").replace("'", "\\'").replace("\n", "\\n").replace("\t", "\\t") + "'"


class S(str):
    """A Prolog string."""


def pl(t):
    if isinstance(t, S):
        return '"' + t.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(t, bool):
        raise TypeError(t)
    if isinstance(t, int):
        return str(t)
    if isinstance(t, float):
        return repr(t)
    if isinstance(t, str):
        return q(t)
    if isinstance(t, list):
        return "[" + ",".join(pl(x) for x in t) + "]"
    if isinstance(t, tuple):
        return q(t[0]) + "(" + ",".join(pl(x) for x in t[1:]) + ")"
    raise TypeError(t)

# ---------------------------------------------------------------- names


def normalise_name(s):
    out = []
    for c in s:
        if "A" <= c <= "Z":
            out.append(c.lower())
        elif "a" <= c <= "z" or "0" <= c <= "9":
            out.append(c)
        else:
            out.append("_")
    s2 = re.sub("_+", "_", "".join(out)).strip("_")
    if s2 == "":
        return "program"
    if "a" <= s2[0] <= "z":
        return s2
    return "p_" + s2


def program_name_from_file(f):
    base = f.rsplit("/", 1)[-1]
    stem = base.rsplit(".", 1)[0] if "." in base else base
    return normalise_name(stem)


def camel_to_snake(s):
    s = s.lstrip("_")
    if not s:
        return None
    out = [s[0].lower()]
    for c in s[1:]:
        out.append("_" + c.lower() if "A" <= c <= "Z" else c)
    return "".join(out)


def default_arg_names(n):
    if n == 0:
        return []
    if n == 1:
        return ["input"]
    return ["input"] + ["arg%d" % i for i in range(2, n)] + ["output"]


def split_io(names):
    if len(names) <= 1:
        return list(names), "none"
    return names[:-1], names[-1]


NUMBER_NAMES = ["minimum", "maximum", "min", "max", "threshold", "limit", "count",
                "n", "size", "length", "number", "amount"]
LIST_NAMES = ["input", "numbers", "items", "list", "values", "xs", "elements"]


def arg_type(n):
    if n in NUMBER_NAMES:
        return "number"
    if n in LIST_NAMES:
        return "list"
    return "value"


def arg_verb(t):
    return "set" if t == "number" else "load"

# ---------------------------------------------------------------- values
NUM_RE = re.compile(r"-?[0-9]+(\.[0-9]+)?")


def parse_number(s):
    if NUM_RE.fullmatch(s):
        return float(s) if "." in s else int(s)
    return None


WS = " \t\n\r"


def parse_list(s):
    if len(s) < 2 or s[0] != "[" or s[-1] != "]":
        return None
    inner = s[1:-1]
    if "[" in inner or "]" in inner:
        return None
    t = inner.strip(WS)
    if t == "":
        return []
    out = []
    for part in t.split(","):
        e = part.strip(WS)
        if e == "" or '"' in e:
            return None
        n = parse_number(e)
        out.append(e if n is None else n)
    return out


def parse_value(ty, s):
    if ty == "number":
        return parse_number(s)
    if ty == "list":
        return parse_list(s)
    if ty == "text":
        return s
    n = parse_number(s)
    if n is not None:
        return n
    lst = parse_list(s)
    if lst is not None:
        return lst
    return s


def value_ok(ty, v):
    if ty == "number":
        return isinstance(v, (int, float))
    if ty == "list":
        return isinstance(v, list)
    if ty == "text":
        return isinstance(v, str)
    return True


def render_value(v):
    if isinstance(v, list):
        return "[" + ",".join(render_value(x) for x in v) + "]"
    if isinstance(v, float):
        return repr(v)
    return str(v)

# ---------------------------------------------------------------- tokens


def tokenize(text):
    """White space splits, except inside ( [ { and quotes; a token that
    starts with a double quote is text (quotes removed)."""
    toks, i, n = [], 0, len(text)
    while True:
        while i < n and text[i] in WS:
            i += 1
        if i >= n:
            return toks
        if text[i] == '"':
            j = text.find('"', i + 1)
            if j < 0:
                toks.append(text[i + 1:])
                i = n
            else:
                toks.append(text[i + 1:j])
                i = j + 1
            continue
        j, depth, quote = i, 0, None
        while j < n:
            c = text[j]
            if quote:
                if c == "\\" and j + 1 < n:
                    j += 2
                    continue
                if c == quote:
                    quote = None
            elif c in WS and depth == 0:
                break
            elif c in "\"'`":
                quote = c
            elif c in "([{":
                depth += 1
            elif c in ")]}":
                depth = max(0, depth - 1)
            j += 1
        toks.append(text[i:j])
        i = j


# ---------------------------------------------------------------- cards


def build_cards(pred, inputs, options):
    cards = []
    for name in inputs:
        t = arg_type(name)
        cards.append((("set_input", name), [arg_verb(t)] + name.split("_"), [t],
                      "Sets the %s input (%s)." % (name, t)))
    purpose = "Runs %s on the loaded inputs." % pred
    words = pred.split("_")
    cards.append(("run", ["run"], [], purpose))
    if words != ["run"]:
        cards.append(("run", words, [], purpose))
    cards += [
        ("show_result", ["show", "result"], [], "Shows the latest result."),
        ("history", ["history"], [], "Lists the commands run so far."),
        ("commands", ["commands"], [], "Lists every command."),
        ("help", ["help"], [], "Shows the documentation."),
        ("reset", ["reset"], [], "Clears inputs, result and history."),
        ("quit", ["quit"], [], "Leaves the REPL."),
    ]
    if ("chat", "true") in options:
        cards += [
            (("chat", "preview"), ["chat", "preview"], ["text"], "Shows the commands a sentence becomes."),
            (("chat", "explain"), ["chat", "explain"], ["text"], "Explains the commands a sentence becomes."),
            (("chat", "run"), ["chat", "run"], ["text"], "Runs the commands a sentence becomes."),
        ]
    return cards


def card_syntax(card):
    _, words, types, _ = card
    slots = ['"<text>"' if t == "text" else "<%s>" % t for t in types]
    return " ".join(words + slots)


def command_term(cid, vals):
    if isinstance(cid, str):
        return cid if not vals else (cid,) + tuple(vals)
    return cid + tuple(vals)


def parse_command(cards, text):
    toks = tokenize(text)
    low = [t.lower() for t in toks]
    for cid, words, types, _ in cards:
        lw = [w.lower() for w in words]
        if low[:len(lw)] != lw or len(toks) != len(lw) + len(types):
            continue
        vals = [parse_value(ty, tk) for ty, tk in zip(types, toks[len(lw):])]
        if any(v is None for v in vals):
            continue
        return command_term(cid, vals)
    return None


def usage_hint(cards, text):
    low = [t.lower() for t in tokenize(text)]
    for card in cards:
        lw = [w.lower() for w in card[1]]
        if card[2] and low[:len(lw)] == lw:
            return card_syntax(card)
    return None


def render_arg(ty, v):
    return '"%s"' % v if ty == "text" else render_value(v)


def render_command(cards, cmd):
    for cid, words, types, _ in cards:
        n = len(types)
        if n == 0:
            ok = command_term(cid, []) == cmd
        else:
            ok = isinstance(cmd, tuple) and len(cmd) > n and command_term(cid, list(cmd[-n:])) == cmd
        if ok:
            vals = list(cmd[-n:]) if n else []
            return " ".join(words + [render_arg(t, v) for t, v in zip(types, vals)])
    return None

# ---------------------------------------------------------------- language


class Lang:
    def __init__(self, name, pred, argnames, options, impl):
        self.name, self.pred, self.argnames, self.options = name, pred, argnames, options
        self.inputs, self.output = split_io(argnames)
        self.cards = build_cards(pred, self.inputs, options)
        self.impl = impl
        self.desc = next((v for k, v in options if k == "description"), "Generated language")


class Fail(Exception):
    pass


def nums(xs):
    if not all(isinstance(x, (int, float)) for x in xs):
        raise TypeError
    return xs


def std_key(x):
    return (0, x) if isinstance(x, (int, float)) else (1, x)


def fmt_w(v):
    return render_value(v)


LANGS = {
    "lt": Lang("list_tools", "prepare_numbers", ["numbers", "minimum", "output"],
               [("chat", "true"), ("description", "List tools")],
               lambda a, m: sorted(set(x for x in nums(a) if x >= nums([m])[0]))),
    "da": Lang("doubler", "double_all", ["items", "output"], [], lambda a: [x * 2 for x in nums(a)]),
    "tot": Lang("totals", "total", ["values", "output"], [("chat", "true")], lambda a: sum(nums(a))),
    "gr": Lang("greeter", "greet", ["name", "output"], [], lambda n: "hello " + fmt_w(n)),
    "cl": Lang("clamper", "clamp_list", ["numbers", "min", "max", "output"], [("chat", "true")],
               lambda a, lo, hi: [max(lo, min(hi, x)) for x in nums(a)]),
    "nv": Lang("never", "never", ["input", "output"], [], None),
    "cr": Lang("crash", "crash", ["input", "output"], [], "crash"),
    "ec": Lang("echo", "echo", ["word"], [], lambda w: True),
    "si": Lang("sorter", "sort_it", ["input", "output"], [], lambda a: sorted(a, key=std_key)),
    "cb": Lang("combiner", "combine", ["input", "arg2", "output"], [], lambda a, e: a + [e]),
    "an": Lang("named", "combine", ["items", "tail", "output"], [], lambda a, e: a + [e]),
}


def initial_state():
    return ([], "none", [])


def docs(L):
    out = "# %s\n\n%s\n\n" % (L.name, L.desc)
    for c in L.cards:
        out += "## `%s`\n\n%s\n\n" % (card_syntax(c), c[3])
    return out


def explain(L, text):
    low = text.lower()
    for c in L.cards:
        s = card_syntax(c)
        if s.startswith(low):
            return "%s: %s" % (s, c[3])
    return 'No card starts with "%s".' % text


def execute(L, st, cmd):
    inputs, result, hist = st
    if isinstance(cmd, tuple) and cmd[0] == "set_input":
        _, n, v = cmd
        card = next((c for c in L.cards if c[0] == ("set_input", n)), None)
        if card is None:
            return st, ("error", ("unknown_input", n))
        ty = card[2][0]
        if not value_ok(ty, v):
            return st, ("error", ("type", n, ty))
        new = [(k, (v if k == n else x)) for k, x in inputs]
        if n not in [k for k, _ in inputs]:
            new.append((n, v))
        return (new, result, hist + [cmd]), ("ok", ("set", n, v))
    if cmd == "run":
        have = dict(inputs)
        missing = [n for n in L.inputs if n not in have]
        if missing:
            return st, ("error", ("missing", missing))
        pi = ("/", L.pred, len(L.argnames))
        if L.impl is None:
            return st, ("error", ("failed", pi))
        if L.impl == "crash":
            return st, ("error", ("exception", pi))
        try:
            v = L.impl(*[have[n] for n in L.inputs])
        except (TypeError, Fail):
            return st, ("error", ("exception", pi))
        if L.output == "none":
            v = "true"
        return (inputs, v, hist + ["run"]), ("ok", v)
    if cmd == "show_result":
        return st, ("ok", result)
    if cmd == "history":
        return st, ("ok", ("lines", [render_command(L.cards, c) for c in hist]))
    if cmd == "commands":
        return st, ("ok", ("lines", [card_syntax(c) for c in L.cards]))
    if cmd == "help":
        return st, ("ok", ("text", docs(L)))
    if cmd == "reset":
        return initial_state(), ("ok", "reset")
    if cmd == "quit":
        return st, ("ok", "quit")
    if isinstance(cmd, tuple) and cmd[0] == "chat":
        _, mode, text = cmd
        cmds = translate(L.inputs, text)
        if mode == "preview":
            return st, ("ok", ("lines", [render_command(L.cards, c) for c in cmds]))
        if mode == "explain":
            return st, ("ok", ("text", "\n".join(["Translated commands:"] +
                                                 [render_command(L.cards, c) for c in cmds])))
        if mode == "run":
            s, rs = initial_state(), []
            for c in cmds:
                s, r = execute(L, s, c)
                rs.append(r)
            return s, ("ok", ("results", rs))
        return st, ("error", ("unknown_chat_mode", mode))
    return st, ("error", ("unknown_command", cmd))


def run_text(L, st, text):
    cmd = parse_command(L.cards, text)
    if cmd is not None:
        return execute(L, st, cmd)
    hint = usage_hint(L.cards, text)
    if hint is not None:
        return st, ("error", ("usage", hint))
    return st, ("error", ("unknown", text))


def session(key, texts):
    L, st, r = LANGS[key], initial_state(), "none"
    for t in texts:
        st, r = run_text(L, st, t)
    return st, r


def state_term(st):
    inputs, result, hist = st
    return ("state", [("-", k, v) for k, v in inputs], result, hist)

# ---------------------------------------------------------------- chat
SEPS = set(" \t\n\r,;:!?()[]{}\"")
THRESH = ["below", "under", "minimum", "min", "least", "above", "over", "threshold", "from"]


def chat_words(text):
    s = "".join(" " if c in SEPS else c for c in text)
    return [p.rstrip(".").lower() for p in s.split(" ") if p.rstrip(".")]


def take_threshold(words):
    for i in range(len(words) - 1):
        if words[i] in THRESH and parse_number(words[i + 1]) is not None:
            return parse_number(words[i + 1]), words[:i + 1] + words[i + 2:]
    return "none", words


def translate(inputs, text):
    t, rest = take_threshold(chat_words(text))
    numbers = [parse_number(w) for w in rest if parse_number(w) is not None]
    out = []
    lst = next((n for n in inputs if arg_type(n) == "list"), None)
    if numbers and lst:
        out.append(("set_input", lst, numbers))
    num = next((n for n in inputs if arg_type(n) == "number"), None)
    if t != "none" and num:
        out.append(("set_input", num, t))
    return out + ["run", "show_result"]
