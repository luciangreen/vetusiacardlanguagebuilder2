// The web app's model, chat runtime and Prolog engine (on the pl2detlog interpreter, as in the page).
//   node --test tests/web/
// The engine tests need pl2detlog.js: $PL2DETLOG, or ../lucianos-web/web/lib/pl2detlog.js, or
// ../pl2detlog/dist/pl2detlog.js. Without it they are skipped.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { welcomeStack, normalise, links, renameCard, fill, matchButton, shortcut, ChatRun, answerText, scriptsProgram, plugin, standaloneHtml, cardByName } from '../../web/stack.js';
import { VCEngine, VC_FILES, headText, plAtom, answerValue } from '../../web/engine-core.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const PL2D_JS = [process.env.PL2DETLOG, path.join(ROOT, '../lucianos-web/web/lib/pl2detlog.js'), path.join(ROOT, '../pl2detlog/dist/pl2detlog.js')].find((f) => f && fs.existsSync(f));
let PL2D = null;
if (PL2D_JS) {
  // loaded as a CommonJS script whatever the package around it says
  const mod = { exports: {} };
  new Function('module', 'exports', 'require', fs.readFileSync(PL2D_JS, 'utf8'))(mod, mod.exports, createRequire(import.meta.url));
  PL2D = globalThis.PL2D;
}
const engine = () => new VCEngine(PL2D, new Map(VC_FILES.map((f) => [f, fs.readFileSync(path.join(ROOT, f), 'utf8')])));
const needs = { skip: PL2D ? false : 'pl2detlog.js not found' };

test('fill: {name} and {name, }', () => {
  assert.equal(fill('Nice to meet you, {name}!', { name: 'Ann' }), 'Nice to meet you, Ann!');
  assert.equal(fill('Goodbye{name, }!', { name: 'Ann' }), 'Goodbye, Ann!');
  assert.equal(fill('Goodbye{name, }!', {}), 'Goodbye!');
  assert.equal(fill('{x}', {}), '');
});

test('matchButton: label, number, contained label', () => {
  const bs = [{ label: 'Ask a Question' }, { label: 'Tell Me a Joke' }];
  assert.equal(matchButton(bs, 'ask a question!'), bs[0]);
  assert.equal(matchButton(bs, '2'), bs[1]);
  assert.equal(matchButton(bs, 'please tell me a joke'), bs[1]);
  assert.equal(matchButton(bs, 'hello'), null);
  assert.equal(matchButton(bs, ''), null);
});

test('shortcut: whole commands and the words of commands with arguments', () => {
  assert.deepEqual(shortcut('show result'), { label: 'show result', insert: 'show result', complete: true });
  assert.deepEqual(shortcut('load numbers <list>'), { label: 'load numbers', insert: 'load numbers ', complete: false, hint: '<list>' });
  assert.equal(shortcut('chat run "<text>"').label, 'chat run');
});

test('the welcome stack: links, renaming keeps them', () => {
  const s = welcomeStack();
  assert.deepEqual(links(s).map((l) => `${l.from}>${l.to}`).sort(), ['Ask Name>Main Menu', 'Main Menu>Goodbye', 'Main Menu>Tell Joke', 'Tell Joke>Main Menu', 'Tell Joke>Tell Joke', 'Welcome>Ask Name', 'Welcome>Tell Joke'].sort());
  assert.ok(renameCard(s, 'Main Menu', 'Menu'));
  assert.equal(cardByName(s, 'Ask Name').next, 'Menu');
  assert.ok(links(s).some((l) => l.to === 'Menu' && l.from === 'Tell Joke'));
  assert.equal(renameCard(s, 'Menu', 'Welcome'), false);
});

test('normalise: a converted Visual Starlog stack, duplicate names, bad input', () => {
  const s = normalise({ title: 'T', origin: 'visualstarlog', cards: [{ name: 'A', text: 'x', buttons: [{ label: 'Next ›', go: 'A' }, { label: 'Open counter', app: 'counter' }, { label: 'Run: X is 1', run: 'X is 1' }] }, { name: 'A' }] });
  assert.equal(s.cards[1].name, 'A 2');
  assert.deepEqual(s.cards[0].elements.map((e) => e.action), [{ go: 'A' }, { app: 'counter' }, { run: 'X is 1' }]);
  assert.equal(s.origin, 'visualstarlog');
  assert.throws(() => normalise({}), /not a VetusiaCard stack/);
});

test('ChatRun: fields, {name}, buttons, going to a card by name', async () => {
  const r = new ChatRun(welcomeStack());
  assert.deepEqual(await r.start(), ["Hello! I'm VetusiaBot. How can I help you today?"]);
  assert.deepEqual(await r.input('Ask a question'), ['Before we start…', 'What is your name?']);
  assert.deepEqual(await r.input('Ann'), ['Nice to meet you, Ann! What would you like to do?']);
  assert.deepEqual(await r.input('goodbye'), ['Goodbye, Ann! Have a great day!']);
  assert.deepEqual(await r.input('welcome'), ["Hello! I'm VetusiaBot. How can I help you today?"]);
  assert.deepEqual(await r.input('what?'), ["I didn't catch that. Try: Ask a Question, Tell Me a Joke."]);
});

test('ChatRun: buttons that run commands, goals and apps go to the hooks', async () => {
  const s = normalise({ cards: [{ name: 'A', buttons: [{ label: 'Sum', run: 'X is 1+2' }, { label: 'Counter', app: 'counter' }] }], algorithm: { source: 'p.', head: { name: 'p', args: [] } } });
  const opened = [];
  const r = new ChatRun(s, { goal: async (g) => [`ran ${g}`], openApp: async (a) => opened.push(a), language: async (t) => [`vclb: ${t}`] });
  await r.start();
  assert.deepEqual(await r.input('sum'), ['ran X is 1+2']);
  assert.deepEqual(await r.input('counter'), ['Opening counter.']);
  assert.deepEqual(opened, ['counter']);
  assert.deepEqual(await r.input('load numbers 1 2'), ['vclb: load numbers 1 2']);
});

test('answerText and answerValue', () => {
  assert.equal(answerValue('VcOut = "Hi there"'), '"Hi there"');
  assert.equal(answerText('"Hi \\"you\\""'), 'Hi "you"');
  assert.equal(answerText("'It\\'s'"), "It's");
  assert.equal(answerText('hello'), 'hello');
  assert.equal(plAtom("it's"), "'it\\'s'");
  assert.equal(headText('prepare_numbers', ['numbers', 'minimum', 'output']), 'prepare_numbers(numbers, minimum, output)');
});

test('plugin and the standalone page', () => {
  const s = welcomeStack();
  const p = plugin(s);
  assert.equal(p.format, 'vetusiacard-plugin/1');
  assert.equal(p.cards.length, 5);
  assert.ok(!('x' in p.cards[0]));
  const html = standaloneHtml(s);
  assert.match(html, /<title>VetusiaBot<\/title>/);
  assert.doesNotMatch(html.split('<script>')[1], /<\/script>[\s\S]*<\/script>/);
  assert.match(scriptsProgram(s), /on_card\('Tell Joke'/);
});

test('engine: analyse, language, steps with the algorithm on its own route', needs, () => {
  const e = engine();
  e.setAlgorithm('double_all([], []).\ndouble_all([X|Xs], [Y|Ys]) :- Y is X * 2, double_all(Xs, Ys).\n');
  const a = e.analyse();
  assert.equal(a.visualstarlog, false);
  assert.deepEqual(a.predicates[0], { name: 'double_all', arity: 2, args: ['input', 'output'] });
  const h = headText('double_all', ['items', 'output']);
  const l = e.language(h);
  assert.deepEqual(l.commands.slice(0, 3), ['load items <list>', 'run', 'double all']);
  assert.ok(l.examples.includes('load items [8,2,5,1]'));
  const s1 = e.step(h, '[chat(true)]', null, 'load items 1 2 3');
  assert.deepEqual(s1.lines, ['Set items to [1,2,3].']);
  const s2 = e.step(h, '[chat(true)]', s1.state, 'double all');
  assert.deepEqual(s2.lines, ['[2,4,6]']);
  assert.equal(s2.runs.length, 1);
  assert.equal(s2.runs[0].goal, 'double_all([1,2,3],VcOut)');
  assert.match(s2.runs[0].route, /C \(JS\)|MNN|C|Prolog/);
  const s3 = e.step(h, '[chat(true)]', s2.state, 'chat run "double 4 5"');
  assert.deepEqual(s3.lines, ['Set items to [4,5].', '[8,10]', '[8,10]']);
  const s4 = e.step(h, '[chat(true)]', s3.state, 'load items [a b]');
  const s5 = e.step(h, '[chat(true)]', s4.state, 'run');
  assert.deepEqual(s5.lines, ['double_all/2 raised an error.']);
});

test('engine: a Visual Starlog presentation becomes a stack', needs, () => {
  const e = engine();
  e.setAlgorithm('title("Hello").\nslide(1, "One", Items) :- G is "Hi" : " " : "there", Items = [heading(G), character("Hello!"), run("X is [1] & [2]")].\nslide(2, "Two", [bullets(["a", "b"]), open("counter")]).\n');
  assert.equal(e.analyse().visualstarlog, true);
  const s = normalise(e.vsStack());
  assert.equal(s.title, 'Hello');
  assert.deepEqual(s.cards.map((c) => c.name), ['One', 'Two']);
  assert.equal(s.cards[0].text, 'Hi there');
  assert.equal(s.cards[0].say, 'Hello!');
  assert.deepEqual(s.cards[0].elements.map((x) => x.action), [{ run: 'X is [1] & [2]' }, { go: 'Two' }]);
  assert.equal(s.cards[1].text, '• a\n• b');
  assert.deepEqual(e.goal('X is [1] & [2]'), ['X = [1,2]']);
  assert.deepEqual(e.goal('1 =:= 2'), ['false.']);
  assert.match(e.goal('X is foo(')[0], /can't read/);
});

test('engine: card scripts run on their own interpreter', needs, async () => {
  const e = engine();
  const s = welcomeStack();
  e.setScripts(scriptsProgram(s));
  const r = new ChatRun(s, { script: async (g) => answerText(e.callScript(g).value) });
  await r.start();
  const out = await r.input('Tell me a joke');
  assert.equal(out.length, 1);
  assert.match(out[0], /cache|backtracking/);
});
