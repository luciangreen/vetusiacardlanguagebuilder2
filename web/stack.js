// VetusiaCard stacks: the model and the chat runtime. Pure (no DOM), so the tests run it in Node.
//
// A stack is a HyperCard-style chatbot:
//   { format: 'vetusiacard/1', title, bot: { name }, start, cards: [card], algorithm, origin? }
//   card     { id, name, text, say, x, y, next, script, elements: [element] }
//   element  { id, type: 'text' | 'field' | 'button' | 'image', x, y, label, var?, src?, action? }
//   action   { go: cardName } | { cmd: 'a VCLB command' } | { run: 'a Starlog goal' }
//            | { app: 'counter' } | { say: 'text' }
//   algorithm null | { source: Prolog text, head: { name, args }, chat: true }
//
// The runtime (ChatRun) enters cards, asks their fields, follows their buttons, and passes anything
// else to the card's Prolog script, then to the stack's algorithm language (VCLB2).

export const FORMAT = 'vetusiacard/1';
let seq = 0;
export const newId = (p = 'e') => `${p}${Date.now().toString(36)}${(++seq).toString(36)}`;

export function newCard(name, x = 40, y = 40) {
  return { id: newId('c'), name, text: '', say: '', x, y, next: '', script: '', elements: [] };
}

export function newElement(type, x = 20, y = 120) {
  const base = { id: newId(), type, x, y };
  if (type === 'field') return { ...base, label: 'What is your name?', var: 'name' };
  if (type === 'button') return { ...base, label: 'Button', action: { go: '' } };
  if (type === 'image') return { ...base, label: 'Picture', src: '' };
  return { ...base, label: 'Text' };
}

// The stack in the image: Welcome, Ask Name, Main Menu, Tell Joke, Goodbye
export function welcomeStack() {
  const c = (name, x, y, text, extra = {}) => ({ ...newCard(name, x, y), text, ...extra });
  const btn = (label, go, x, y) => ({ ...newElement('button', x, y), label, action: { go } });
  const welcome = c('Welcome', 300, 30, "Hello! I'm VetusiaBot. How can I help you today?");
  welcome.elements = [btn('Ask a Question', 'Ask Name', 20, 150), btn('Tell Me a Joke', 'Tell Joke', 190, 150)];
  const ask = c('Ask Name', 60, 200, 'Before we start…', { next: 'Main Menu' });
  ask.elements = [{ ...newElement('field', 20, 110), label: 'What is your name?', var: 'name' }];
  const menu = c('Main Menu', 300, 200, 'Nice to meet you, {name}! What would you like to do?');
  menu.elements = [btn('Tell a Joke', 'Tell Joke', 20, 150), btn('Goodbye', 'Goodbye', 190, 150)];
  const joke = c('Tell Joke', 540, 200, '', {
    script: '% What the bot says on this card, worked out in Prolog (pl2detlog runs it).\n' +
      'on_card(\'Tell Joke\', _Vars, Say) :-\n' +
      '    Jokes = ["Why did the developer go broke? Because he used up all his cache!",\n' +
      '             "Why do Prolog programmers like trees? They are good at backtracking."],\n' +
      '    length(Jokes, N), I is 1 + random(N), nth1(I, Jokes, Say).\n'
  });
  joke.elements = [btn('Another', 'Tell Joke', 20, 150), btn('Main Menu', 'Main Menu', 190, 150)];
  const bye = c('Goodbye', 780, 200, 'Goodbye{name, }! Have a great day!');
  return { format: FORMAT, title: 'VetusiaBot', bot: { name: 'VetusiaBot' }, start: 'Welcome', cards: [welcome, ask, menu, joke, bye], algorithm: null };
}

// A stack from anything that looks like one (an opened file, an old version)
export function normalise(s) {
  if (!s || typeof s !== 'object' || !Array.isArray(s.cards)) throw new Error('This is not a VetusiaCard stack.');
  const cards = s.cards.map((c, i) => ({
    ...newCard(String(c.name ?? `Card ${i + 1}`), num(c.x, 40 + (i % 4) * 220), num(c.y, 40 + Math.floor(i / 4) * 160)),
    ...(c.id ? { id: String(c.id) } : {}),
    text: str(c.text), say: str(c.say), next: str(c.next), script: str(c.script),
    elements: [
      ...(Array.isArray(c.elements) ? c.elements : []).map((e) => ({ ...newElement(e.type ?? 'text'), ...e })),
      // buttons from a converted Visual Starlog file
      ...(Array.isArray(c.buttons) ? c.buttons : []).map((b, j) => ({ ...newElement('button', 20 + (j % 2) * 170, 150 + Math.floor(j / 2) * 44), label: str(b.label), action: actionOf(b) }))
    ]
  }));
  const names = new Set();
  for (const c of cards) { let n = c.name, k = 2; while (names.has(n)) n = `${c.name} ${k++}`; c.name = n; names.add(n); }
  return {
    format: FORMAT, title: str(s.title) || 'Untitled stack', bot: { name: str(s.bot?.name) || 'VetusiaBot' },
    start: names.has(s.start) ? s.start : cards[0]?.name ?? '',
    cards, algorithm: s.algorithm && typeof s.algorithm.source === 'string' ? s.algorithm : null,
    ...(s.origin ? { origin: String(s.origin) } : {})
  };
}
const str = (v) => (v == null ? '' : String(v));
const num = (v, d) => (Number.isFinite(+v) && v !== '' && v != null ? +v : d);
function actionOf(b) {
  if (b.go) return { go: str(b.go) };
  if (b.run) return { run: str(b.run) };
  if (b.app) return { app: str(b.app) };
  if (b.cmd) return { cmd: str(b.cmd) };
  return { say: str(b.say) };
}

export const cardByName = (stack, name) => stack.cards.find((c) => c.name === name) ?? null;

// The arrows of the map: [{ from, to, label }] for buttons that go to a card and for "next"
export function links(stack) {
  const out = [];
  for (const c of stack.cards) {
    for (const e of c.elements) if (e.type === 'button' && e.action?.go && cardByName(stack, e.action.go)) out.push({ from: c.name, to: e.action.go, label: e.label });
    if (c.next && cardByName(stack, c.next)) out.push({ from: c.name, to: c.next, label: 'next' });
  }
  return out;
}

// Renaming a card keeps every link to it
export function renameCard(stack, from, to) {
  if (!to || from === to || cardByName(stack, to)) return false;
  for (const c of stack.cards) {
    if (c.name === from) c.name = to;
    if (c.next === from) c.next = to;
    for (const e of c.elements) if (e.action?.go === from) e.action.go = to;
  }
  if (stack.start === from) stack.start = to;
  return true;
}

// {name} is the answer saved as name; {name, } adds ", " before it only if there is one (and
// nothing if not): "Goodbye{name, }!" is "Goodbye, Ann!" or "Goodbye!"
export function fill(text, vars) {
  return String(text ?? '').replace(/\{(\w+)(?:,\s*)?\}/g, (m, k) => {
    const v = vars[k];
    if (m.includes(',')) return v ? `, ${v}` : '';
    return v ?? '';
  });
}

const norm = (s) => String(s ?? '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();

// The button a line means: its label, its number in the list, or a label it contains
export function matchButton(buttons, text) {
  const t = norm(text);
  if (!t) return null;
  const n = Number(t);
  if (Number.isInteger(n) && n >= 1 && n <= buttons.length) return buttons[n - 1];
  return buttons.find((b) => norm(b.label) === t)
    ?? buttons.find((b) => norm(b.label).length >= 3 && (t.includes(norm(b.label)) || norm(b.label).includes(t) && t.length >= 3))
    ?? null;
}

// The words of a command, as a shortcut button: 'load numbers <list>' -> { label: 'load numbers',
// insert: 'load numbers ', complete: false }; 'show result' -> runs at once
export function shortcut(syntax) {
  const i = syntax.search(/\s["<]/);
  if (i < 0) return { label: syntax, insert: syntax, complete: true };
  return { label: syntax.slice(0, i), insert: `${syntax.slice(0, i)} `, complete: false, hint: syntax.slice(i + 1) };
}

// The chat. hooks (all optional, async):
//   language(text) -> [lines]     the stack's algorithm language (VCLB2)
//   script(goalText) -> string    a card's Prolog script (on_card/3, on_text/4), or null
//   goal(text) -> [lines]         a Starlog or Prolog goal (Visual Starlog's run buttons)
//   openApp(id)                   a LucianOS app
export class ChatRun {
  constructor(stack, hooks = {}) {
    this.stack = stack;
    this.hooks = hooks;
    this.vars = {};
    this.card = null;
    this.asking = [];   // fields still to ask on this card
    this.visits = 0;
  }

  get buttons() { return this.card ? this.card.elements.filter((e) => e.type === 'button') : []; }

  async start() { this.vars = {}; return this.enter(this.stack.start || this.stack.cards[0]?.name); }

  async enter(name) {
    const card = cardByName(this.stack, name);
    if (!card) return [`There is no card called ${name}.`];
    if (++this.visits > 200) return ['That goes round in a circle.'];
    this.card = card;
    const out = [];
    const text = fill(card.text, this.vars).trim();
    if (text) out.push(text);
    for (const e of card.elements) if (e.type === 'text' && e.label.trim()) out.push(fill(e.label, this.vars));
    const said = await this.script('on_card', [card.name]);
    if (said) out.push(said);
    if (card.say) out.push(fill(card.say, this.vars));
    this.asking = card.elements.filter((e) => e.type === 'field');
    if (this.asking.length) out.push(fill(this.asking[0].label, this.vars));
    else if (card.next && !this.buttons.length) out.push(...await this.enter(card.next));
    this.visits = 0;
    return out;
  }

  async input(text) {
    const t = String(text ?? '').trim();
    if (!t) return [];
    if (this.asking.length) {
      const f = this.asking.shift();
      if (f.var) this.vars[f.var] = t;
      if (this.asking.length) return [fill(this.asking[0].label, this.vars)];
      if (this.card.next) return this.enter(this.card.next);
      return [`Thanks${this.vars[f.var] ? `, ${this.vars[f.var]}` : ''}.`];
    }
    const b = matchButton(this.buttons, t);
    if (b) return this.press(b);
    // a card by name ("go to Main Menu"; just "Main Menu" when no algorithm could mean it)
    const go = this.stack.cards.find((c) => norm(t) === `go to ${norm(c.name)}` || (!this.stack.algorithm && norm(c.name) === norm(t)));
    if (go) return this.enter(go.name);
    const said = await this.script('on_text', [this.card?.name ?? '', t]);
    if (said) return [said];
    if (this.stack.algorithm && this.hooks.language) return this.hooks.language(t);
    const labels = this.buttons.map((x) => x.label);
    return [labels.length ? `I didn't catch that. Try: ${labels.join(', ')}.` : "I didn't catch that."];
  }

  async press(b) {
    const a = b.action ?? {};
    if (a.go) return this.enter(a.go);
    if (a.cmd) return this.hooks.language ? this.hooks.language(a.cmd) : ['This stack has no algorithm.'];
    if (a.run) return this.hooks.goal ? this.hooks.goal(a.run) : [a.run];
    if (a.app) { await this.hooks.openApp?.(a.app); return [`Opening ${a.app}.`]; }
    if (a.say) return [fill(a.say, this.vars)];
    return [];
  }

  // on_card(Card, Vars, Say) or on_text(Card, Vars, Text, Say), when the card has a script
  async script(name, args) {
    if (!this.hooks.script || !this.card?.script?.includes(name)) return null;
    const vars = `[${Object.entries(this.vars).map(([k, v]) => `${q(k)}-${q(v)}`).join(',')}]`;
    const goal = name === 'on_card' ? `on_card(${q(args[0])}, ${vars}, VcOut)` : `on_text(${q(args[0])}, ${vars}, ${q(args[1])}, VcOut)`;
    try { return await this.hooks.script(goal); } catch { return null; }
  }
}

const q = (s) => {
  s = String(s);
  return /^[a-z][A-Za-z0-9_]*$/.test(s) ? s : `'${s.replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/\n/g, '\\n')}'`;
};

// A toplevel answer's value as text: "Why..." or 'It''s' or hello -> the text
export function answerText(v) {
  if (v == null) return null;
  const s = v.trim();
  if (/^".*"$/s.test(s)) { try { return JSON.parse(s); } catch { return s.slice(1, -1); } }
  if (/^'.*'$/s.test(s)) return s.slice(1, -1).replace(/\\'/g, "'").replace(/''/g, "'").replace(/\\n/g, '\n').replace(/\\\\/g, '\\');
  return s;
}

// All the cards' scripts as one Prolog program
export const scriptsProgram = (stack) => stack.cards.map((c) => c.script || '').filter((s) => s.trim()).join('\n\n');

// A chatbot plug-in for the LucianOS chatbot: what it says and does, without the editor
export function plugin(stack) {
  return { format: 'vetusiacard-plugin/1', title: stack.title, bot: stack.bot, start: stack.start, cards: stack.cards.map(({ name, text, say, next, script, elements }) => ({ name, text, say, next, script, elements: elements.map(({ type, label, var: v, action }) => ({ type, label, ...(v ? { var: v } : {}), ...(action ? { action } : {}) })) })), algorithm: stack.algorithm };
}

// A web page of the chatbot that runs on its own (cards, fields and buttons; the Prolog parts say
// they need LucianOS)
export function standaloneHtml(stack) {
  const data = JSON.stringify(plugin(stack)).replace(/</g, '\\u003c');
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(stack.title)}</title>
<style>
body{margin:0;font:16px system-ui,sans-serif;background:#f3f1ec;color:#222;display:flex;justify-content:center}
main{max-width:640px;width:100%;display:flex;flex-direction:column;height:100vh}
h1{font-size:18px;margin:12px 16px}#log{flex:1;overflow:auto;padding:8px 16px}
.m{max-width:80%;margin:6px 0;padding:8px 12px;border-radius:14px;white-space:pre-wrap}.bot{background:#fff;border:1px solid #ddd}.you{background:#2e9e4f;color:#fff;margin-left:auto}
#chips{padding:4px 16px}#chips button{margin:3px;border:1px solid #2e9e4f;background:#fff;color:#2e9e4f;border-radius:14px;padding:6px 12px;font:inherit}
form{display:flex;gap:8px;padding:12px 16px}input{flex:1;font:inherit;padding:8px;border-radius:8px;border:1px solid #bbb}
</style></head><body><main><h1>${esc(stack.title)}</h1><div id="log"></div><div id="chips"></div>
<form id="f"><input id="t" placeholder="Type your message…" autocomplete="off"><button>Send</button></form></main>
<script>
const S=${data};const vars={};let card=null,asking=[];
const by=n=>S.cards.find(c=>c.name===n);const norm=s=>String(s||'').toLowerCase().replace(/[^a-z0-9]+/g,' ').trim();
const fill=t=>String(t||'').replace(/\\{(\\w+)(?:,\\s*)?\\}/g,(m,k)=>m.includes(',')?(vars[k]?', '+vars[k]:''):(vars[k]||''));
const log=document.getElementById('log'),chips=document.getElementById('chips');
function say(t,who){if(!t)return;const d=document.createElement('div');d.className='m '+who;d.textContent=t;log.append(d);log.scrollTop=1e9}
function btns(){return card?card.elements.filter(e=>e.type==='button'):[]}
function show(){chips.textContent='';for(const b of btns()){const x=document.createElement('button');x.type='button';x.textContent=b.label;x.onclick=()=>{say(b.label,'you');press(b)};chips.append(x)}}
function enter(n,d=0){const c=by(n);if(!c||d>50)return;card=c;say(fill(c.text),'bot');for(const e of c.elements)if(e.type==='text')say(fill(e.label),'bot');
if(c.script)say('(This card has a Prolog script: run the stack in VetusiaCard in LucianOS for it.)','bot');say(fill(c.say),'bot');
asking=c.elements.filter(e=>e.type==='field');if(asking.length)say(fill(asking[0].label),'bot');else if(c.next&&!btns().length)return enter(c.next,d+1);show()}
function press(b){const a=b.action||{};if(a.go)return enter(a.go);if(a.say)return say(fill(a.say),'bot');say('That needs VetusiaCard in LucianOS (Prolog or apps).','bot')}
document.getElementById('f').onsubmit=e=>{e.preventDefault();const i=document.getElementById('t'),t=i.value.trim();i.value='';if(!t)return;say(t,'you');
if(asking.length){const f=asking.shift();if(f.var)vars[f.var]=t;if(asking.length)say(fill(asking[0].label),'bot');else if(card.next)enter(card.next);return}
const b=btns().find(x=>norm(x.label)===norm(t))||btns()[Number(t)-1];if(b)return press(b);say("I didn't catch that. Try a button.",'bot')};
enter(S.start||S.cards[0].name);
</script></body></html>
`;
}
