// VetusiaCard's Prolog engine: VCLB2 and the algorithm on the pl2detlog interpreter, in the page
// (or in Node, for the tests). No server and no swipl.
//
//   const e = new VCEngine(PL2D, files)      files: Map of path -> text (vclb2.pl, src/*.pl, prolog/*.pl)
//   e.setAlgorithm(text)
//   await e.analyse()                        -> { visualstarlog, predicates: [{ name, arity, args }] }
//   await e.language(head, options)          -> { commands, examples, docs, inputs }
//   await e.step(head, options, state, text) -> { kind, lines, state, result, runs: [{ goal, route, why, ms }] }
//   await e.vsStack()                        -> a stack (Visual Starlog presentation as cards)
//
// Two interpreters: one runs VCLB2 (prolog/vcweb.pl: parsing, state, docs), the other runs only the
// algorithm, so pl2detlog compiles it and picks the fastest exact route (C as JavaScript, Detlog MNN
// or Prolog, its answers checked against Prolog). VCLB2 asks for each run of the algorithm
// ({ need: goal }), and the answer goes back to it as known(Goal, Outcome).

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

export class VCEngine {
  constructor(PL2D, files, { store = null } = {}) {
    this.P = PL2D;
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

  // the cards' Prolog scripts (on_card/3, on_text/4), on their own interpreter: the fastest route
  setScripts(text) {
    if (text === this.scriptText) return;
    this.scriptText = text;
    this.scripts.setProgram(text);
  }
  // goalText binds VcOut; -> { value (its text, as Prolog writes it) | null, route, ms }
  callScript(goalText) {
    const name = /^(\w+)\(/.exec(goalText)?.[1];
    if (!name || !new RegExp(`\\b${name}\\s*\\(`).test(this.scriptText || '')) return { value: null, route: null, ms: 0 };
    const t0 = Date.now();
    const a = this.scripts.run(goalText);
    const v = a.status === 'true' && a.answers && a.answers[0] != null ? answerValue(a.answers[0]) : null;
    return { value: v, route: a.route || 'Prolog', ms: Date.now() - t0, error: a.error || null };
  }
  goal(text) { return this.request(['kind(goal)', `text(${plAtom(text)})`]).lines; }

  analyse() { return this.request(['kind(analyse)', 'file(\'algorithm.pl\')']); }
  vsStack() { return this.request(['kind(vs)', 'file(\'algorithm.pl\')']); }
  language(head, options = '[chat(true)]') { return this.request(['kind(language)', `head(${head})`, `options(${options})`]); }

  // one line from the user; the algorithm's runs go to its own interpreter
  step(head, options, state, text) {
    const known = [];
    const runs = [];
    for (let i = 0; i < 20; i++) {
      const terms = ['kind(step)', `head(${head})`, `options(${options})`, `text(${plAtom(text)})`, 'external(true)', ...known];
      if (state) terms.push(`state(${state})`);
      const r = this.request(terms);
      if (!r.need) return { ...r, runs };
      const t0 = Date.now();
      const a = this.alg.run(r.need);
      const ms = Date.now() - t0;
      let outcome;
      if (a.error) outcome = 'caught';
      else if (a.status === 'true') { const v = a.answers && a.answers[0] != null ? answerValue(a.answers[0]) : null; outcome = v === null ? 'true' : `value(${plAtom(v)})`; }
      else outcome = 'false';
      runs.push({ goal: r.need, route: a.route || 'Prolog', why: a.why || '', ms, ok: a.status === 'true' });
      known.push(`known(${plAtom(r.need)}, ${outcome})`);
    }
    throw new Error('the algorithm was asked for too many times in one line');
  }
}
