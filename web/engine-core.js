// VetusiaCard's Prolog engine: VCLB2 and the algorithm on the pl2detlog interpreter, in the page
// (or in Node, for the tests). No server and no swipl.
//
//   const e = new VCEngine(PL2D, files)      files: Map of path -> text (vclb2.pl, src/*.pl, prolog/*.pl)
//   e.setAlgorithm(text)
//   await e.analyse()                        -> { visualstarlog, predicates: [{ name, arity, args }] }
//   await e.language(head, options)          -> { commands, examples, docs, inputs }
//   await e.step(head, options, state, text) -> { kind, lines, state, result, runs: [{ goal, route, why, ms }] }
//   e.cSource('algorithm' | 'scripts', goal) -> the C program pl2detlog compiles the goal to
//   await e.vsStack()                        -> a stack (Visual Starlog presentation as cards)
//
// Three interpreters: one runs VCLB2 (prolog/vcweb.pl: parsing, state, docs), one runs only the
// algorithm and one only the cards' scripts. VCLB2 asks for each run of the algorithm
// ({ need: goal }), and the answer goes back to it as known(Goal, Outcome).
//
// The algorithm's and the scripts' goals are compiled to C (pl2detlog's toC export of the Detlog
// MNN conversion) and run as C:
//   - native C, when the engine has a C compiler (options.cc: Node, or a desktop shell);
//   - otherwise pl2detlog's C route in JavaScript ("C (JS)"), the C program's modes run as JS.
// Each goal's first run is checked against Prolog; a goal that does not convert (one with side
// effects such as random/1 or assert/1) runs on Prolog, and its trace says why.

export const VC_FILES = ['vclb2.pl', 'src/names.pl', 'src/values.pl', 'src/tokens.pl', 'src/cards.pl', 'src/state.pl',
  'src/parse.pl', 'src/lang.pl', 'src/run.pl', 'src/chat.pl', 'src/docs.pl', 'src/scan.pl', 'src/repl.pl',
  'prolog/vcweb.pl', 'prolog/json_out.pl', 'prolog/vs2stack.pl'];

// a Prolog atom, quoted
export function plAtom(s) {
  s = String(s);
  if (/^[a-z][A-Za-z0-9_]*$/.test(s)) return s;
  return `'${s.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\n/g, '\\n').replace(/\t/g, '\\t')}'`;
}

// a head term: prepare_numbers(numbers, minimum, output)
export function headText(name, args) {
  return args.length ? `${plAtom(name)}(${args.map(plAtom).join(', ')})` : plAtom(name);
}

export function optionsText({ chat = true, description = null } = {}) {
  const o = [`chat(${chat ? 'true' : 'false'})`];
  if (description) o.push(`description(${plAtom(description)})`);
  return `[${o.join(', ')}]`;
}

// the value in a toplevel answer "VcOut = [5, 8]"
export function answerValue(answer) {
  const m = /^VcOut = ([\s\S]*)$/.exec(answer.trim());
  return m ? m[1] : null;
}

// options.cc: native C. { compile(code) -> Promise<handle|null>, run(handle, args) ->
// Promise<{ stdout, stderr, status, ms }>, where?, background? } (for example cc on Node, or the
// LucianOS server's /api/c). background: compiling is slow, so a goal's first run uses C in
// JavaScript while its native program compiles.
export class VCEngine {
  constructor(PL2D, files, { store = null, cc = null } = {}) {
    this.P = PL2D;
    this.cc = cc;
    this.files = files instanceof Map ? files : new Map(Object.entries(files));
    const io = {
      cwd: '',
      readFile: (p) => (this.files.has(p) ? this.files.get(p) : null),
      writeFile: (p, text, append) => { this.files.set(p, (append && this.files.get(p) || '') + text); },
      stat: (p) => (this.files.has(p) ? 'file' : [...this.files.keys()].some((k) => k.startsWith(`${p}/`)) ? 'dir' : null),
      list: (p) => { const pre = p ? `${p.replace(/\/$/, '')}/` : ''; return [...new Set([...this.files.keys()].filter((k) => k.startsWith(pre)).map((k) => k.slice(pre.length).split('/')[0]))]; },
      deleteFile: (p) => { this.files.delete(p); },
      tmpDir: '.tmp'
    };
    this.vc = new PL2D.Interpreter({ io, store });
    this.alg = new PL2D.Interpreter({ io, store });
    this.scripts = new PL2D.Interpreter({ io, store });
    this.scriptText = null;
    this.algorithm = null;
    this.setAlgorithm('');
  }

  setAlgorithm(text) {
    if (text === this.algorithm) return;
    this.algorithm = text;
    this.files.set('algorithm.pl', text);
    this.vc.loadFiles(['prolog/vcweb.pl', 'algorithm.pl']);
    this.alg.setProgram(text);
  }

  // one request to VCLB2: terms (Prolog text, without full stops) -> the reply's JSON
  request(terms) {
    this.files.set('vc/request.pl', terms.map((t) => `${t}.\n`).join(''));
    const r = this.vc.run('vcweb_main');
    const line = (r.output || '').split('\n').find((l) => l.startsWith('VCJSON '));
    if (!line) throw new Error(r.error || r.errOutput || 'VCLB2 gave no reply');
    const json = JSON.parse(line.slice(7));
    if (json.error) throw new Error(json.error);
    return json;
  }

  // the cards' Prolog scripts (on_card/3, on_text/4), on their own interpreter, compiled to C
  setScripts(text) {
    if (text === this.scriptText) return;
    this.scriptText = text;
    this.scripts.setProgram(text);
  }
  // goalText binds VcOut; -> { value (its text, as Prolog writes it) | null, route, why, ms }
  async callScript(goalText) {
    const name = /^(\w+)\(/.exec(goalText)?.[1];
    if (!name || !new RegExp(`\\b${name}\\s*\\(`).test(this.scriptText || '')) return { value: null, route: null, ms: 0 };
    const a = await this.runC(this.scripts, goalText);
    const v = a.status === 'true' && a.answers[0] != null ? answerValue(a.answers[0]) : null;
    return { value: v, route: a.route, why: a.why, ms: a.ms, error: a.error };
  }

  // ---- C
  // goal on interpreter it, compiled to C -> { status, answers, error, route, why, ms }
  async runC(it, goal) {
    const P = this.P;
    const t0 = Date.now();
    const was = P.SWI_WRITE;
    P.SWI_WRITE = true;
    const done = (res, route, why) => ({
      status: res.error ? 'error' : res.answers.length ? 'true' : 'false',
      answers: res.answers.map((x) => (typeof x === 'string' ? x : x.text)), error: res.error || null, route, why, ms: Date.now() - t0
    });
    try {
      const plan = it.plan(goal);
      if (!plan.detlog) { const r = it.run(goal); return done(r, 'Prolog', `not compiled to C: ${plan.why || 'it does not convert'}`); }
      const vc = plan.vc ??= {};
      const prolog = () => { const r = it.runProlog(goal); return { ...r, answers: (r.answers || []).slice(0, 1) }; };
      if (vc.prolog) return done(prolog(), 'Prolog', vc.prolog);
      let res = null, route, why;
      if (this.cc && !vc.noNative) {
        const native = async () => {
          if (!vc.handle) {
            vc.handle = await this.cc.compile(this.cCode(it, plan));
            if (!vc.handle) { vc.noNative = 'the C compiler refused the program'; return null; }
          }
          return this.cc.run(vc.handle, ['--events', '--first', '--no-ref']);
        };
        try {
          let out = null;
          if (this.cc.background && !vc.ready) {
            // a slow compiler (the server's, ~1 s): this run uses C in JavaScript while the native
            // program compiles; the goal's later runs are native C
            vc.warming ??= native().then((o) => { vc.ready = !!o && o.status === 0; if (!vc.ready && !vc.noNative) vc.noNative = (o && o.stderr) || 'the C program failed'; }, (e) => { vc.noNative = e.message; });
            vc.pending = true;
          } else out = await native();
          if (out) {
            // pl2detlog reads the C program's output (its answers between marks)
            const keep = it.nativeC;
            it.nativeC = { compile: () => vc.handle, run: () => out };
            plan.cHandle = vc.handle;
            try { res = it.runNativeC(plan); } finally { it.nativeC = keep; }
            route = 'C';
            why = `compiled to C and run natively${this.cc.where ? ` on ${this.cc.where}` : ''} (${out.ms != null ? `${Number(out.ms).toFixed(1)} ms in C` : 'done'})`;
          }
        } catch (e) { vc.noNative = e.message; res = null; }
      }
      if (!res) {
        res = it.runDetlog(plan, true);
        const modes = P.nativeModesOf(plan.detlog).length;
        route = modes ? 'C (JS)' : 'MNN';
        const native = vc.noNative ? ` (native C: ${vc.noNative})` : vc.pending ? '; native C is compiling for the next run of this goal' : this.cc ? '' : ' (no C compiler here)';
        why = modes ? `compiled to C; its C modes run as JavaScript${native}`
          : `compiled to C, but no predicate here has a C mode in JavaScript (closures such as include/3 stay in the Detlog MNN)${vc.pending ? '; native C is compiling for the next run of this goal' : '; with a C compiler it runs as native C'}`;
      }
      // the first native run is checked against Prolog too
      if (route === 'C' && vc.checked !== undefined && vc.nativeChecked === undefined) {
        const pr = it.runProlog(goal);
        const first = (r) => [r.error ? 'error' : '', (r.answers || []).slice(0, 1).map((x) => x.text).join()].join('|');
        vc.nativeChecked = !res.error && first(pr) === first(res);
        if (!vc.nativeChecked) { vc.noNative = 'its answer differs from Prolog\'s'; vc.ready = false; res = it.runDetlog(plan, true); route = 'C (JS)'; why = 'compiled to C; native C\'s answer differed from Prolog\'s, so its C modes run as JavaScript'; }
        else why += ', checked against Prolog';
      }
      // the first run is checked against Prolog
      if (vc.checked === undefined) {
        const pr = it.runProlog(goal);
        const first = (r) => [r.error ? 'error' : '', (r.answers || []).slice(0, 1).map((x) => x.text).join()].join('|');
        vc.checked = !res.error && first(pr) === first(res);
        if (!vc.checked) {
          vc.prolog = res.error ? `the C route raised ${res.error}: Prolog runs it` : 'the C route\'s answer differs from Prolog\'s: Prolog runs it';
          return done({ ...pr, answers: (pr.answers || []).slice(0, 1) }, 'Prolog', vc.prolog);
        }
        why += ', checked against Prolog';
        if (route === 'C') vc.nativeChecked = true;
      }
      return done(res, route, why);
    } finally { P.SWI_WRITE = was; }
  }

  cCode(it, plan) {
    return this.P.toC(plan.conv.text, { queries: plan.conv.queries, source: plan.conv.source, checked: it.checked, swiWrite: true }).code;
  }

  // the C program a goal compiles to, or null (with why) when it does not convert
  cSource(which, goal) {
    const it = which === 'scripts' ? this.scripts : this.alg;
    const plan = it.plan(goal);
    if (!plan.detlog) return { code: null, why: plan.why || 'it does not convert' };
    return { code: this.cCode(it, plan), why: null };
  }

  goal(text) { return this.request(['kind(goal)', `text(${plAtom(text)})`]).lines; }

  analyse() { return this.request(['kind(analyse)', 'file(\'algorithm.pl\')']); }
  vsStack() { return this.request(['kind(vs)', 'file(\'algorithm.pl\')']); }
  language(head, options = '[chat(true)]') { return this.request(['kind(language)', `head(${head})`, `options(${options})`]); }

  // one line from the user; the algorithm's runs go to its own interpreter, compiled to C
  async step(head, options, state, text) {
    const known = [];
    const runs = [];
    for (let i = 0; i < 20; i++) {
      const terms = ['kind(step)', `head(${head})`, `options(${options})`, `text(${plAtom(text)})`, 'external(true)', ...known];
      if (state) terms.push(`state(${state})`);
      const r = this.request(terms);
      if (!r.need) return { ...r, runs };
      const a = await this.runC(this.alg, r.need);
      let outcome;
      if (a.error) outcome = 'caught';
      else if (a.status === 'true') { const v = a.answers[0] != null ? answerValue(a.answers[0]) : null; outcome = v === null ? 'true' : `value(${plAtom(v)})`; }
      else outcome = 'false';
      runs.push({ goal: r.need, route: a.route, why: a.why, ms: a.ms, ok: a.status === 'true' });
      known.push(`known(${plAtom(r.need)}, ${outcome})`);
    }
    throw new Error('the algorithm was asked for too many times in one line');
  }
}
