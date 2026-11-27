// VetusiaCard: drag and drop chatbots in a HyperCard-style editor, for LucianOS.
//
// Edit: cards are the conversation's screens (Card view), connected on the Map, with Prolog scripts
// (Script) and an algorithm whose command language VCLB2 builds (Algorithm). Run: the chat, with
// buttons for the card's replies, for the algorithm's commands (whole commands, or their first words
// to finish typing), and examples.
//
// Prolog runs on pl2detlog in the page: VCLB2 on one interpreter, the algorithm and the scripts each
// on their own, so pl2detlog compiles each goal to C and runs it as C (native C where the host
// offers a C compiler, otherwise its C route in JavaScript), checked against Prolog.
// A Visual Starlog presentation is converted into cards (not run through VCLB) and runs as a
// plug-in of the LucianOS chatbot.
import { api } from '/shared/api.js';
import { welcomeStack, normalise, newCard, newElement, cardByName, links, renameCard, ChatRun, shortcut, answerText, scriptsProgram, plugin, standaloneHtml, FORMAT } from './web/stack.js';
import { headText, optionsText } from './web/engine-core.js';
import { loadEngine } from './web/engine.js';

const $ = (id) => document.getElementById(id);
const el = (tag, props = {}, ...kids) => {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v == null) continue;
    if (k === 'class') n.className = v;
    else if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else if (k === 'dataset') Object.assign(n.dataset, v);
    else if (k === 'value' || k === 'checked' || k === 'selected' || (k in n && typeof v !== 'string')) n[k] = v;
    else n.setAttribute(k, v);
  }
  n.append(...kids.flat().filter((x) => x != null && x !== false));
  return n;
};
const inFrame = window.parent !== window;
const FOLDER = 'Documents/VetusiaCard';
const LIST_TOOLS = `% An algorithm for the stack: VCLB2 turns it into commands.
prepare_numbers(Input, Minimum, Output) :-
    include(at_least(Minimum), Input, Filtered),
    sort(Filtered, Output).

at_least(Minimum, Value) :- Value >= Minimum.
`;
const FACE = `<svg viewBox="0 0 120 120" aria-hidden="true"><rect x="22" y="30" width="76" height="62" rx="22" fill="#f2f2f2" stroke="#999"/><rect x="32" y="42" width="56" height="34" rx="14" fill="#1d1f24"/><circle cx="48" cy="59" r="7" fill="#4be37a"/><circle cx="72" cy="59" r="7" fill="#4be37a"/><path d="M50 70q10 6 20 0" stroke="#4be37a" stroke-width="3" fill="none"/><line x1="60" y1="30" x2="60" y2="16" stroke="#999" stroke-width="3"/><circle cx="60" cy="14" r="5" fill="#4be37a"/><rect x="14" y="50" width="10" height="22" rx="4" fill="#ddd"/><rect x="96" y="50" width="10" height="22" rx="4" fill="#ddd"/></svg>`;

let stack = welcomeStack();
let current = stack.cards[0].name;
let selected = null;          // an element id
let view = 'card';
let file = null;              // where the stack is saved
let dirty = false;
let lastAnalysis = null;

const status = (t, bad = false) => { $('status').textContent = t; $('status').classList.toggle('error', bad); };
const changed = () => { dirty = true; };
const card = () => cardByName(stack, current) ?? stack.cards[0];

// ---------------------------------------------------------------- the cards list
function drawCards() {
  const ol = $('cardList');
  ol.textContent = '';
  stack.cards.forEach((c, i) => {
    const li = el('li', { class: c.name === current ? 'on' : '', draggable: 'true', title: c.name,
      onclick: () => { current = c.name; selected = null; draw(); },
      ondragstart: (e) => e.dataTransfer.setData('text/x-vc-card', String(i)),
      ondragover: (e) => { if (e.dataTransfer.types.includes('text/x-vc-card')) { e.preventDefault(); li.classList.add('over'); } },
      ondragleave: () => li.classList.remove('over'),
      ondrop: (e) => {
        e.preventDefault(); li.classList.remove('over');
        const from = Number(e.dataTransfer.getData('text/x-vc-card'));
        if (Number.isInteger(from) && from !== i) { const [m] = stack.cards.splice(from, 1); stack.cards.splice(i, 0, m); changed(); draw(); }
      } }, c.name, c.name === stack.start ? el('span', { class: 'star', title: 'The chat starts here' }, '★') : null);
    ol.append(li);
  });
}

function addCard() {
  let n = stack.cards.length + 1, name = `Card ${n}`;
  while (cardByName(stack, name)) name = `Card ${++n}`;
  const c = newCard(name, 40 + ((stack.cards.length) % 4) * 220, 40 + Math.floor(stack.cards.length / 4) * 170);
  c.text = 'What the bot says on this card.';
  stack.cards.push(c);
  current = name; selected = null; changed(); draw();
}

// ---------------------------------------------------------------- Card view
function cardView() {
  const c = card();
  const canvas = el('div', { class: 'vc-canvas' },
    el('div', { class: 'vc-cardname' }, c.name),
    el('textarea', { class: 'vc-msg', 'aria-label': 'What the bot says', value: c.text, placeholder: 'What the bot says…', oninput: (e) => { c.text = e.target.value; changed(); } }),
    Object.assign(el('div', { class: 'vc-face' }), { innerHTML: FACE }));
  for (const e of c.elements) canvas.append(elementNode(c, e));
  canvas.addEventListener('dragover', (e) => { if (e.dataTransfer.types.includes('text/x-vc-el')) { e.preventDefault(); canvas.classList.add('drop'); } });
  canvas.addEventListener('dragleave', () => canvas.classList.remove('drop'));
  canvas.addEventListener('drop', (e) => {
    canvas.classList.remove('drop');
    const type = e.dataTransfer.getData('text/x-vc-el');
    if (!type) return;
    e.preventDefault();
    const r = canvas.getBoundingClientRect(), k = r.width / canvas.offsetWidth;
    addElement(type, Math.round((e.clientX - r.left) / k), Math.round((e.clientY - r.top) / k));
  });
  canvas.addEventListener('pointerdown', (e) => { if (e.target === canvas) { selected = null; drawInspector(); drawSelection(canvas); } });
  return canvas;
}

function elementNode(c, e) {
  let body;
  if (e.type === 'field') body = [e.label, el('small', {}, `answer saved as {${e.var || '…'}}`)];
  else if (e.type === 'image') body = [e.src ? '' : e.label];
  else body = [e.label];
  const n = el('div', { class: `vc-el ${e.type}${selected === e.id ? ' sel' : ''}`, dataset: { id: e.id }, tabindex: '0' }, ...body);
  if (e.type === 'image' && e.src) n.style.backgroundImage = `url("${e.src.replace(/"/g, '%22')}")`;
  n.style.left = `${e.x}px`; n.style.top = `${e.y}px`;
  // drag to move (mouse, pen or touch)
  n.addEventListener('pointerdown', (ev) => {
    ev.stopPropagation();
    selected = e.id; drawInspector(); drawSelection(n.parentElement);
    const k = n.parentElement.getBoundingClientRect().width / n.parentElement.offsetWidth;
    const sx = ev.clientX, sy = ev.clientY, ox = e.x, oy = e.y;
    n.setPointerCapture(ev.pointerId);
    const move = (m) => {
      e.x = Math.max(0, Math.min(500, Math.round(ox + (m.clientX - sx) / k)));
      e.y = Math.max(36, Math.min(360, Math.round(oy + (m.clientY - sy) / k)));
      n.style.left = `${e.x}px`; n.style.top = `${e.y}px`; changed();
    };
    const up = () => { n.removeEventListener('pointermove', move); n.removeEventListener('pointerup', up); drawInspector(); };
    n.addEventListener('pointermove', move); n.addEventListener('pointerup', up);
  });
  n.addEventListener('keydown', (ev) => {
    const d = ev.shiftKey ? 10 : 1;
    const moves = { ArrowLeft: [-d, 0], ArrowRight: [d, 0], ArrowUp: [0, -d], ArrowDown: [0, d] };
    if (moves[ev.key]) { ev.preventDefault(); e.x += moves[ev.key][0]; e.y += moves[ev.key][1]; n.style.left = `${e.x}px`; n.style.top = `${e.y}px`; changed(); }
    if (ev.key === 'Delete' || ev.key === 'Backspace') { ev.preventDefault(); removeElement(e.id); }
  });
  return n;
}

function drawSelection(canvas) {
  for (const n of canvas.querySelectorAll('.vc-el')) n.classList.toggle('sel', n.dataset.id === selected);
}

function addElement(type, x, y) {
  const c = card();
  const e = newElement(type, x ?? 20 + (c.elements.length % 3) * 170, y ?? 140 + Math.floor(c.elements.length / 3) * 50);
  if (type === 'button') e.action = { go: stack.cards.find((k) => k.name !== c.name)?.name ?? '' };
  c.elements.push(e);
  selected = e.id;
  if (view !== 'card') view = 'card';
  changed(); draw();
}

function removeElement(id) {
  const c = card();
  c.elements = c.elements.filter((e) => e.id !== id);
  selected = null; changed(); draw();
}

// ---------------------------------------------------------------- Map view
function mapView() {
  const box = el('div', { class: 'vc-map' });
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  const defs = `<defs><marker id="vcarrow" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto"><path d="M0,0L10,5L0,10z" fill="currentColor"/></marker></defs>`;
  svg.innerHTML = defs;
  box.append(svg);
  const nodes = new Map();
  for (const c of stack.cards) {
    const ports = c.elements.filter((e) => e.type === 'button').map((b) => el('span', { class: 'port', title: 'Drag onto a card to link this button', dataset: { id: b.id } }, b.label));
    const n = el('div', { class: `vc-node${c.name === current ? ' on' : ''}`, dataset: { name: c.name } },
      el('h3', {}, c.name === stack.start ? '★ ' : '', c.name),
      el('p', {}, c.text || (c.script ? '(Prolog script)' : '')),
      el('div', { class: 'ports' }, ports));
    n.style.left = `${c.x}px`; n.style.top = `${c.y}px`;
    nodes.set(c.name, n);
    n.addEventListener('dblclick', () => { current = c.name; view = 'card'; draw(); });
    n.addEventListener('pointerdown', (ev) => {
      const port = ev.target.closest('.port');
      ev.preventDefault();
      if (port) return linkDrag(ev, c, port, box, svg, nodes);
      current = c.name; selected = null;
      for (const m of nodes.values()) m.classList.toggle('on', m === n);
      drawCards(); drawInspector();
      const sx = ev.clientX, sy = ev.clientY, ox = c.x, oy = c.y;
      n.setPointerCapture(ev.pointerId);
      const move = (m) => { c.x = Math.max(0, ox + m.clientX - sx); c.y = Math.max(0, oy + m.clientY - sy); n.style.left = `${c.x}px`; n.style.top = `${c.y}px`; arrows(svg, nodes); changed(); };
      const up = () => { n.removeEventListener('pointermove', move); n.removeEventListener('pointerup', up); };
      n.addEventListener('pointermove', move); n.addEventListener('pointerup', up);
    });
    box.append(n);
  }
  requestAnimationFrame(() => arrows(svg, nodes));
  return box;
}

function arrows(svg, nodes) {
  for (const p of [...svg.querySelectorAll('path.l, text')]) p.remove();
  const centre = (n) => ({ x: n.offsetLeft + n.offsetWidth / 2, y: n.offsetTop + n.offsetHeight / 2, w: n.offsetWidth / 2, h: n.offsetHeight / 2 });
  for (const l of links(stack)) {
    const a = nodes.get(l.from), b = nodes.get(l.to);
    if (!a || !b) continue;
    const A = centre(a), B = centre(b);
    let d;
    if (a === b) d = `M${A.x + A.w} ${A.y} c60 -50 60 50 0 30`;
    else {
      // from the edge of one box to the edge of the other
      const edge = (P, Q) => { const dx = Q.x - P.x, dy = Q.y - P.y; const t = Math.min(P.w / Math.abs(dx || 1e-9), P.h / Math.abs(dy || 1e-9)); return { x: P.x + dx * t, y: P.y + dy * t }; };
      const s = edge(A, B), e = edge(B, A);
      d = `M${s.x} ${s.y} L${e.x} ${e.y}`;
    }
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    path.setAttribute('d', d); path.setAttribute('class', 'l'); path.setAttribute('marker-end', 'url(#vcarrow)');
    path.style.color = 'var(--quiet)';
    svg.append(path);
  }
}

function linkDrag(ev, from, port, box, svg, nodes) {
  const r = box.getBoundingClientRect();
  const line = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  line.setAttribute('class', 'l'); line.style.stroke = 'var(--vc-green)';
  svg.append(line);
  const pr = port.getBoundingClientRect();
  const sx = pr.left + pr.width / 2 - r.left, sy = pr.top + pr.height / 2 - r.top;
  let target = null;
  const move = (m) => {
    line.setAttribute('d', `M${sx} ${sy} L${m.clientX - r.left} ${m.clientY - r.top}`);
    const over = document.elementFromPoint(m.clientX, m.clientY)?.closest('.vc-node');
    for (const n of nodes.values()) n.classList.toggle('target', n === over);
    target = over?.dataset.name ?? null;
  };
  const up = () => {
    removeEventListener('pointermove', move); removeEventListener('pointerup', up);
    line.remove();
    for (const n of nodes.values()) n.classList.remove('target');
    const b = from.elements.find((e) => e.id === port.dataset.id);
    if (b && target) { b.action = { go: target }; changed(); status(`“${b.label}” on ${from.name} now goes to ${target}.`); }
    arrows(svg, nodes);
  };
  addEventListener('pointermove', move); addEventListener('pointerup', up);
}

// ---------------------------------------------------------------- Script view
function scriptView() {
  const c = card();
  const ta = el('textarea', { spellcheck: 'false', 'aria-label': `Prolog script of ${c.name}`, value: c.script, placeholder: `% Prolog for the card "${c.name}". pl2detlog compiles it to C.`, oninput: (e) => { c.script = e.target.value; changed(); } });
  const q = (s) => `'${s.replace(/'/g, "\\'")}'`;
  const insert = (t) => { ta.value = `${ta.value.replace(/\s*$/, '')}${ta.value.trim() ? '\n\n' : ''}${t}`; c.script = ta.value; changed(); };
  const out = el('pre', { class: 'vc-cmds' }, 'Hooks (all optional):\n  on_card(Card, Vars, Say)          what the bot also says when the card opens\n  on_text(Card, Vars, Text, Say)    a reply to what the user typed that no button took\nVars is a list of Name-Value pairs: the answers saved by fields, e.g. [name-\'Ann\'].');
  return el('div', { class: 'vc-pane' },
    el('div', { class: 'row' },
      el('strong', {}, `Script of ${c.name}`), el('span', { class: 'spacer' }),
      el('button', { onclick: () => insert(`on_card(${q(c.name)}, Vars, Say) :-\n    (   member(name-Name, Vars)\n    ->  format(string(Say), "Hello again, ~w!", [Name])\n    ;   Say = "Hello!"\n    ).`) }, 'Add on_card'),
      el('button', { onclick: () => insert(`on_text(${q(c.name)}, _Vars, Text, Say) :-\n    sub_atom(Text, _, _, _, help),\n    Say = "Press a button, or type a command.".`) }, 'Add on_text'),
      el('button', { onclick: () => checkScripts(out) }, 'Check')),
    ta, out);
}

async function checkScripts(out) {
  out.textContent = 'Compiling…';
  try {
    const e = await loadEngine();
    e.setScripts(scriptsProgram(stack));
    out.textContent = e.scripts.loadError ? `Mistake: ${e.scripts.loadError}` : 'The scripts read correctly. Each hook is compiled to C when it runs (Run mode shows the route, and Show C the program).';
  } catch (err) { out.textContent = err.message; }
}

// ---------------------------------------------------------------- Algorithm view
function algorithmView() {
  const a = stack.algorithm;
  const src = el('textarea', { spellcheck: 'false', 'aria-label': 'The algorithm, in Prolog', value: a?.source ?? '', placeholder: 'Paste a Prolog algorithm (or a Visual Starlog presentation), or open a .pl file.' });
  const result = el('div', { class: 'vc-preds' });
  const analyse = async () => {
    result.textContent = 'Reading…';
    try {
      const e = await loadEngine();
      e.setAlgorithm(src.value);
      const r = e.analyse();
      lastAnalysis = r;
      result.textContent = '';
      if (r.visualstarlog) {
        result.append(el('div', { class: 'vc-banner' },
          el('p', {}, 'This is a Visual Starlog presentation. It becomes a chatbot plug-in for the LucianOS chatbot: one card per slide, with Next and Back, its Starlog goals worked out, a button for each goal and app.'),
          el('button', { class: 'primary', onclick: () => convertVS(e, src.value) }, 'Convert to a chatbot plug-in')));
        return;
      }
      if (!r.predicates.length) { result.append(el('p', { class: 'quiet' }, 'No predicates found.')); return; }
      result.append(el('p', { class: 'quiet' }, 'Choose the algorithm (most central first) and name its arguments: the last is the output.'));
      r.predicates.slice(0, 12).forEach((p, i) => {
        const names = p.args.map((n) => el('input', { type: 'text', value: n, 'aria-label': `Argument ${n}` }));
        result.append(el('div', { class: 'vc-pred' },
          el('strong', {}, `${p.name}/${p.arity}`), ...names,
          el('button', { class: i === 0 ? 'primary' : '', onclick: () => build(e, src.value, p.name, names.map((x) => x.value.trim() || 'arg')) }, 'Build language')));
      });
    } catch (err) { result.textContent = err.message; }
  };
  const remove = () => { stack.algorithm = null; changed(); draw(); status('The stack has no algorithm now.'); };
  const pane = el('div', { class: 'vc-pane' },
    el('div', { class: 'row' },
      el('strong', {}, 'Algorithm'), el('span', { class: 'spacer' }),
      el('button', { onclick: () => { src.value = LIST_TOOLS; } }, 'Example'),
      el('button', { onclick: () => openDialog(['.pl', '.pro']) }, 'Open .pl…'),
      el('button', { class: 'primary', onclick: analyse }, 'Analyse'),
      a ? el('button', { onclick: remove }, 'Remove') : null),
    src, result);
  if (a?.head) pane.append(languageSummary(a));
  return pane;
}

function languageSummary(a) {
  const box = el('div', {}, el('p', { class: 'quiet' }, `Commands for ${headText(a.head.name, a.head.args)} (built by VCLB2):`));
  const pre = el('pre', { class: 'vc-cmds' }, '…');
  box.append(pre);
  loadEngine().then((e) => { e.setAlgorithm(a.source); const l = e.language(headText(a.head.name, a.head.args), optionsText({ chat: a.chat !== false })); pre.textContent = l.commands.join('\n'); }).catch((err) => { pre.textContent = err.message; });
  return box;
}

async function build(e, source, name, args) {
  try {
    e.setAlgorithm(source);
    const l = e.language(headText(name, args), optionsText({ chat: true }));
    stack.algorithm = { source, head: { name, args }, chat: true };
    // a card with a button for each whole command, if the stack has none yet
    if (!stack.cards.some((c) => c.elements.some((x) => x.action?.cmd))) {
      let cname = `Try ${name}`, k = 2;
      while (cardByName(stack, cname)) cname = `Try ${name} ${k++}`;
      const c = newCard(cname, 40, 420);
      c.text = `I can run ${name}. Press a command, or type one, e.g. ${l.examples[0]}.`;
      l.commands.map(shortcut).filter((s) => s.complete).slice(0, 6).forEach((s, i) => {
        c.elements.push({ ...newElement('button', 20 + (i % 3) * 165, 150 + Math.floor(i / 3) * 46), label: s.label, action: { cmd: s.insert } });
      });
      stack.cards.push(c);
    }
    changed(); draw();
    status(`Built the language of ${name}/${args.length}: ${l.commands.length} commands. Press ▶ Run to try it.`);
  } catch (err) { status(err.message, true); }
}

async function convertVS(e, source) {
  try {
    e.setAlgorithm(source);
    const s = normalise(e.vsStack());
    s.algorithm = { source, head: null, vs: true };
    s.bot = { name: stack.bot?.name || 'VetusiaBot' };
    stack = s; current = s.start; selected = null; file = null; changed();
    view = 'map'; draw();
    status(`Converted “${s.title}”: ${s.cards.length} cards. In Run mode it talks through the LucianOS chatbot.`);
  } catch (err) { status(err.message, true); }
}

// ---------------------------------------------------------------- inspector
function drawInspector() {
  const box = $('inspector');
  box.textContent = '';
  const c = card();
  const e = c.elements.find((x) => x.id === selected);
  const field = (label, input) => [el('label', {}, label), input];
  const text = (obj, key, label, area = false) => field(label, el(area ? 'textarea' : 'input', { type: 'text', value: obj[key] ?? '', rows: area ? 3 : null, oninput: (ev) => { obj[key] = ev.target.value; changed(); if (view === 'card' && key !== 'text') redrawLater(); } }));
  const cardSelect = (value, onchange, none = '—') => el('select', { onchange: (ev) => { onchange(ev.target.value); changed(); redrawLater(); } },
    el('option', { value: '' }, none), ...stack.cards.map((k) => el('option', { value: k.name, selected: k.name === value }, k.name)));
  if (!e) {
    const name = el('input', { type: 'text', value: c.name, onchange: (ev) => { const to = ev.target.value.trim(); if (renameCard(stack, c.name, to)) { current = to; changed(); draw(); } else { ev.target.value = c.name; status(to ? `There is already a card called ${to}.` : 'A card needs a name.', true); } } });
    box.append(el('h2', {}, 'Card'), ...field('Name', name),
      ...text(c, 'text', 'What the bot says ({name} shows a saved answer)', true),
      ...text(c, 'say', 'Then also says'),
      ...field('Then goes to (after its fields, if it has no buttons)', cardSelect(c.next, (v) => { c.next = v; })),
      el('label', {}, el('input', { type: 'checkbox', checked: stack.start === c.name, style: 'width:auto', onchange: (ev) => { if (ev.target.checked) { stack.start = c.name; changed(); drawCards(); } } }), ' The chat starts here'),
      el('p', { class: 'quiet' }, 'Drag Button, Field, Text or Image onto the card. Select one to change it.'),
      stack.cards.length > 1 ? el('button', { class: 'danger', onclick: () => deleteCard(c) }, 'Delete card') : null);
    return;
  }
  box.append(el('h2', {}, { button: 'Button', field: 'Field', text: 'Text', image: 'Image' }[e.type]));
  if (e.type === 'field') box.append(...text(e, 'label', 'Question'), ...text(e, 'var', 'Save answer as'));
  else if (e.type === 'image') box.append(...text(e, 'label', 'Description'), ...text(e, 'src', 'Picture (address or data: URL)'));
  else box.append(...text(e, 'label', e.type === 'text' ? 'Text the bot says' : 'Label', e.type === 'text'));
  if (e.type === 'button') {
    const kinds = { go: 'Go to card', cmd: 'Run a command', run: 'Run a Prolog/Starlog goal', app: 'Open a LucianOS app', say: 'Say something' };
    const kind = Object.keys(kinds).find((k) => e.action && k in e.action) ?? 'go';
    const sel = el('select', { onchange: (ev) => { e.action = { [ev.target.value]: '' }; changed(); drawInspector(); redrawLater(); } }, ...Object.entries(kinds).map(([k, v]) => el('option', { value: k, selected: k === kind }, v)));
    box.append(...field('When pressed', sel));
    if (kind === 'go') box.append(...field('Card', cardSelect(e.action.go, (v) => { e.action = { go: v }; })));
    else box.append(...text(e.action, kind, { cmd: 'Command (e.g. load numbers 8 2 5 1)', run: 'Goal (e.g. X is 2 + 3)', app: 'App (e.g. counter)', say: 'Text' }[kind]));
  }
  box.append(el('button', { class: 'danger', onclick: () => removeElement(e.id) }, 'Delete'));
}
let redrawTimer = null;
const redrawLater = () => { clearTimeout(redrawTimer); redrawTimer = setTimeout(() => { const keep = document.activeElement; drawView(); drawCards(); keep?.focus?.(); }, 250); };

function deleteCard(c) {
  if (!confirm(`Delete the card “${c.name}”?`)) return;
  stack.cards = stack.cards.filter((k) => k !== c);
  if (stack.start === c.name) stack.start = stack.cards[0].name;
  current = stack.cards[0].name; selected = null; changed(); draw();
}

// ---------------------------------------------------------------- drawing
function drawView() {
  const v = $('view');
  v.textContent = '';
  v.append({ card: cardView, map: mapView, script: scriptView, algorithm: algorithmView }[view]());
  for (const t of document.querySelectorAll('.vc-tabs button')) t.classList.toggle('on', t.dataset.view === view);
}
function draw() {
  $('title').value = stack.title;
  drawCards(); drawView(); drawInspector();
}

// ---------------------------------------------------------------- run mode
let run = null;
let character = null;
let langState = null;

function say(text, who = 'bot') {
  if (!text) return;
  const log = $('log');
  log.append(el('div', { class: `vc-m ${who}` }, text));
  log.scrollTop = log.scrollHeight;
}
let lastC = null;   // the last algorithm goal, for Export › C program
function traceRun(label, r, which, goal = label) {
  trace(`${label}\n  ${r.ok === false ? 'failed' : 'ran'} on ${r.route} in ${r.ms} ms${r.why ? ` (${r.why})` : ''}${r.error ? ` – ${r.error}` : ''}`);
  if (r.route !== 'Prolog') $('trace').append(el('button', { type: 'button', class: 'mini', onclick: () => showC(which, goal) }, 'Show C'), '\n');
}

async function showC(which, goal) {
  const dlg = $('dlg');
  dlg.textContent = '';
  let code = null, why = null;
  try { ({ code, why } = (await loadEngine()).cSource(which, goal)); } catch (err) { why = err.message; }
  dlg.append(el('h3', {}, 'Compiled to C'), el('p', { class: 'quiet' }, goal),
    code ? el('pre', { class: 'vc-cmds', style: 'max-height:55vh;overflow:auto' }, code) : el('p', {}, `Not compiled to C: ${why}`),
    el('div', { class: 'row' },
      code ? el('button', { onclick: () => download(`${safe(goal.replace(/\(.*/s, ''))}.c`, code, 'text/x-c') }, 'Download .c') : null,
      code ? el('button', { onclick: () => navigator.clipboard?.writeText(code) }, 'Copy') : null,
      el('span', { class: 'spacer' }), el('button', { onclick: () => dlg.close() }, 'Close')));
  dlg.showModal();
}

function trace(line) {
  const t = $('trace');
  if (t.dataset.fresh !== '1') { t.textContent = ''; t.dataset.fresh = '1'; }
  t.append(`${line}\n`);
  t.scrollTop = t.scrollHeight;
}

async function startRun() {
  document.querySelector('main.vc').classList.add('running');
  document.body.classList.add('running');
  $('run').hidden = false;
  $('mode').textContent = '✎ Edit';
  $('runBot').innerHTML = FACE;
  $('runTitle').textContent = stack.bot?.name || stack.title;
  $('log').textContent = ''; $('trace').textContent = "The algorithm's and the scripts' goals are compiled to C by pl2detlog."; $('trace').dataset.fresh = '0';
  $('shortcuts').textContent = ''; $('examples').textContent = ''; $('noCommands').hidden = false;
  langState = null;
  const a = stack.algorithm;
  const needsProlog = !!a || stack.cards.some((c) => c.script.trim() || c.elements.some((e) => e.action?.run || e.action?.cmd));
  let engine = null;
  if (needsProlog) {
    say('Compiling the Prolog…', 'sys');
    try {
      engine = await loadEngine();
      engine.setAlgorithm(a?.source ?? '');
      engine.setScripts(scriptsProgram(stack));
      if (engine.scripts.loadError) say(`A card's script has a mistake: ${engine.scripts.loadError}`, 'sys');
      $('trace').textContent = `The algorithm's and the scripts' goals are compiled to C by pl2detlog and run ${engine.cc ? `as native C on ${engine.cc.where || 'this computer'}` : 'on its C route in JavaScript (no C compiler here)'}.`;
    } catch (err) { say(err.message, 'sys'); }
    $('log').textContent = '';
  }
  const head = a?.head ? headText(a.head.name, a.head.args) : null;
  const opts = optionsText({ chat: a?.chat !== false });
  if (engine && head) {
    try {
      const l = engine.language(head, opts);
      $('noCommands').hidden = true;
      const seen = new Set();
      for (const s of l.commands.map(shortcut)) {
        if (seen.has(s.label)) continue;
        seen.add(s.label);
        $('shortcuts').append(el('button', { type: 'button', class: s.complete ? '' : 'part', title: s.complete ? `Run “${s.label}”` : `Start “${s.label} ${s.hint}”`,
          onclick: () => { if (s.complete) send(s.insert); else { const i = $('sayIn'); i.value = s.insert; i.focus(); } } }, s.complete ? s.label : `${s.label} …`));
      }
      for (const x of l.examples) $('examples').append(el('li', { tabindex: '0', onclick: () => send(x), onkeydown: (ev) => { if (ev.key === 'Enter') send(x); } }, x));
    } catch (err) { say(err.message, 'sys'); }
  }
  const hooks = {
    language: engine && head ? async (t) => {
      const r = await engine.step(head, opts, langState, t);
      langState = r.state;
      for (const x of r.runs) { lastC = { which: 'algorithm', goal: x.goal }; traceRun(x.goal, x, 'algorithm'); }
      return r.lines;
    } : null,
    script: engine ? async (g) => {
      const r = await engine.callScript(g);
      if (r.route) traceRun(g.replace(/,\s*VcOut\)$/, ', Say)'), r, 'scripts', g);
      return answerText(r.value);
    } : null,
    goal: engine ? async (t) => { trace(`?- ${t}`); return engine.goal(t); } : null,
    openApp: async (id) => {
      if (inFrame) parent.postMessage({ type: 'lucianos.do', text: `open ${id}` }, location.origin);
      else window.open(`/apps/${id}/`, '_blank');
    }
  };
  run = new ChatRun(stack, hooks);
  // a Visual Starlog plug-in talks through the one LucianOS chatbot
  if (stack.origin === 'visualstarlog') await mountChatbot();
  reply(await run.start());
}

async function mountChatbot() {
  try {
    const { mountCharacter } = await import('/shared/character/character.js');
    character = await mountCharacter({
      help: () => `I'm presenting “${stack.title}”. Say a slide's name, next, back, or press a button.`,
      greeting: () => `Here is “${stack.title}”.`,
      handle: async (cmd, text) => {
        const t = /^(next|forward)\b/i.test(text) ? (run.buttons.find((b) => /next/i.test(b.label))?.label ?? text)
          : /^(back|previous)\b/i.test(text) ? (run.buttons.find((b) => /back/i.test(b.label))?.label ?? text) : text;
        say(text, 'you');
        const lines = await run.input(t);
        showButtons(); for (const l of lines) say(l);
        return lines.join(' ') || '';
      }
    });
    say('The LucianOS chatbot is presenting this stack: talk to it, or type here.', 'sys');
  } catch { character = null; }
}

function reply(lines) {
  for (const l of lines) say(l);
  if (character && lines.length) character.say(lines.join(' '));
  showButtons();
}

function showButtons() {
  const box = $('replies');
  box.textContent = '';
  for (const b of run?.buttons ?? []) box.append(el('button', { type: 'button', onclick: () => send(b.label) }, b.label));
}

async function send(text) {
  const t = String(text).trim();
  if (!t || !run) return;
  say(t, 'you');
  $('sayIn').value = '';
  try { reply(await run.input(t)); } catch (err) { say(`Sorry, that went wrong: ${err.message}`, 'sys'); }
}

function stopRun() {
  document.querySelector('main.vc').classList.remove('running');
  document.body.classList.remove('running');
  $('run').hidden = true;
  $('mode').textContent = '▶ Run';
  character?.destroy?.(); character = null;
  run = null;
  draw();
}

// ---------------------------------------------------------------- files
function download(name, text, type = 'application/json') {
  const a = el('a', { href: URL.createObjectURL(new Blob([text], { type })), download: name });
  document.body.append(a); a.click(); a.remove();
}
const safe = (s) => String(s).replace(/[\\/:*?"<>|]+/g, '-').trim() || 'stack';

async function save() {
  stack.title = $('title').value.trim() || 'Untitled stack';
  const text = JSON.stringify(stack, null, 2);
  const path = file ?? `${FOLDER}/${safe(stack.title)}.vcard.json`;
  try {
    await api.files.write(path, text, { mkdirs: true, force: true });
    file = path; dirty = false;
    status(`Saved ${path}.`);
  } catch {
    download(`${safe(stack.title)}.vcard.json`, text);
    dirty = false;
    status('Downloaded the stack (LucianOS files are not available here).');
  }
}

async function openDialog(exts = ['.vcard.json', '.json', '.pl', '.pro']) {
  const dlg = $('dlg');
  dlg.textContent = '';
  const list = el('ul');
  dlg.append(el('h3', {}, 'Open'), el('p', { class: 'quiet' }, `A stack (.vcard.json), a Prolog algorithm or a Visual Starlog presentation (.pl), from ${FOLDER} or your device.`), list,
    el('div', { class: 'row' },
      el('button', { onclick: () => { dlg.close(); $('fileIn').click(); } }, 'From this device…'),
      el('button', { onclick: () => { dlg.close(); stack = welcomeStack(); current = stack.start; file = null; draw(); status('The example stack: VetusiaBot.'); } }, 'Example: VetusiaBot'),
      el('span', { class: 'spacer' }), el('button', { onclick: () => dlg.close() }, 'Cancel')));
  dlg.showModal();
  try {
    const walk = async (dir, depth = 0) => {
      const r = await api.files.list(dir);
      for (const x of r.entries) {
        if (x.type === 'dir' && depth < 2) await walk(x.path, depth + 1);
        else if (exts.some((e) => x.name.toLowerCase().endsWith(e))) list.append(el('li', {}, el('button', { onclick: async () => { dlg.close(); const f = await api.files.read(x.path); load(x.name, f.content, x.path); } }, x.path)));
      }
    };
    await walk(FOLDER);
    await walk('Documents/Visual Starlog').catch(() => {});
    if (!list.children.length) list.append(el('li', { class: 'quiet' }, `Nothing in ${FOLDER} yet.`));
  } catch { list.append(el('li', { class: 'quiet' }, 'LucianOS files are not available here: open from this device.')); }
}

async function load(name, text, path = null) {
  try {
    if (/\.json$/i.test(name)) {
      stack = normalise(JSON.parse(text));
      current = stack.start; selected = null; file = path; dirty = false;
      view = 'card'; draw();
      status(`Opened ${name}.`);
    } else {
      // a Prolog file: the stack's algorithm (or a Visual Starlog presentation to convert)
      stack.algorithm = { source: text, head: null, chat: true };
      view = 'algorithm'; draw();
      status(`Read ${name}: press Analyse.`);
    }
  } catch (err) { status(err.message, true); }
}

async function exportAs(kind) {
  const base = safe(stack.title);
  if (kind === 'html') download(`${base}.html`, standaloneHtml(stack), 'text/html');
  if (kind === 'stack') download(`${base}.vcard.json`, JSON.stringify(stack, null, 2));
  if (kind === 'plugin') {
    const text = JSON.stringify(plugin(stack), null, 2);
    try { await api.files.write(`${FOLDER}/plugins/${base}.vcplugin.json`, text, { mkdirs: true, force: true }); status(`Saved the chatbot plug-in in ${FOLDER}/plugins/.`); } catch { download(`${base}.vcplugin.json`, text); }
  }
  if (kind === 'c') {
    if (!lastC) return status('Run the chatbot and use a command that runs the algorithm first: its goal is compiled to C.', true);
    return showC(lastC.which, lastC.goal);
  }
  if (kind === 'pl') { if (stack.algorithm) download(`${base}.pl`, stack.algorithm.source, 'text/plain'); else status('The stack has no algorithm.', true); }
}

// ---------------------------------------------------------------- wiring
$('title').addEventListener('input', (e) => { stack.title = e.target.value; changed(); });
$('new').onclick = () => {
  if (dirty && !confirm('Start a new stack? Unsaved changes will be lost.')) return;
  const c = newCard('Welcome', 40, 40); c.text = 'Hello! How can I help you today?';
  stack = { format: FORMAT, title: 'Untitled stack', bot: { name: 'VetusiaBot' }, start: 'Welcome', cards: [c], algorithm: null };
  current = 'Welcome'; selected = null; file = null; dirty = false; view = 'card'; draw();
};
$('open').onclick = () => openDialog();
$('save').onclick = save;
$('addCard').onclick = addCard;
$('plus').onclick = addCard;
for (const p of document.querySelectorAll('.pal')) {
  p.addEventListener('dragstart', (e) => { e.dataTransfer.setData('text/x-vc-el', p.dataset.el); e.dataTransfer.effectAllowed = 'copy'; });
  p.addEventListener('click', () => addElement(p.dataset.el));
}
for (const t of document.querySelectorAll('.vc-tabs button')) t.onclick = () => { view = t.dataset.view; selected = null; drawView(); drawInspector(); };
$('export').onchange = (e) => { const k = e.target.value; e.target.value = ''; if (k) exportAs(k); };
$('mode').onclick = () => (run ? stopRun() : startRun());
$('restart').onclick = async () => { $('log').textContent = ''; langState = null; reply(await run.start()); };
$('say').addEventListener('submit', (e) => { e.preventDefault(); send($('sayIn').value); });
$('fileIn').addEventListener('change', async (e) => { const f = e.target.files[0]; e.target.value = ''; if (f) load(f.name, await f.text()); });
addEventListener('keydown', (e) => { if ((e.metaKey || e.ctrlKey) && e.key === 's') { e.preventDefault(); save(); } });
addEventListener('beforeunload', (e) => { if (dirty) { e.preventDefault(); e.returnValue = ''; } });

// The LucianOS chatbot: while VetusiaCard is in front, "run", "edit", "add a card", "save" work here
if (inFrame) {
  addEventListener('message', async (e) => {
    if (e.source !== parent || e.origin !== location.origin || e.data?.type !== 'lucianos.command' || character) return;
    const t = String(e.data.text).toLowerCase();
    let r = null;
    if (/^(run|test|try)\b/.test(t)) { if (!run) await startRun(); r = 'Running the chatbot.'; }
    else if (/^(edit|stop)\b/.test(t)) { if (run) stopRun(); r = 'Back to editing.'; }
    else if (/add (a )?card/.test(t)) { addCard(); r = `Added ${current}.`; }
    else if (/^save\b/.test(t)) { await save(); r = 'Saved.'; }
    else if (run) { say(e.data.text, 'you'); const lines = await run.input(e.data.text); reply(lines); r = lines.join(' '); }
    parent.postMessage({ type: 'lucianos.reply', id: e.data.id, text: r }, location.origin);
  });
  parent.postMessage({ type: 'lucianos.commands', names: ['run', 'edit', 'add a card', 'save'] }, location.origin);
}

draw();
status('Drag Button, Field, Text or Image onto the card; connect cards on the Map; press ▶ Run to chat.');
