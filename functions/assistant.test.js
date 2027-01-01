// The owner's rule: nothing goes to Gemini unless he picks Gemini for that
// question. The real Claude and Gemini libraries run here against two local
// servers standing in for the two companies, and each counts what it gets.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { after, before, beforeEach, test } from 'node:test';

import Anthropic from '@anthropic-ai/sdk';
import { GoogleGenAI } from '@google/genai';

import {
  answer,
  CLAUDE_MODEL,
  GEMINI_MODEL,
  isOwner,
  NO_KEY,
  readRequest,
} from './assistant.js';

const got = { claude: [], gemini: [] };
let fail = {}; // provider -> [status, message]
let hang = false; // the AI never answers
let failSearch = false; // Gemini refuses requests with the search tool
// What the AI asks to see, one round each: photo numbers, or [tool, input].
let looks = [];
const call = (look) =>
  typeof look[0] === 'string' ? look : ['look_at_photos', { numbers: look }];
let searched = false; // the AI answers after a web search
const QUOTA =
  'You exceeded your current quota, please check your plan and billing details.';
const PAGE = { url: 'https://parts.example/d4ze', title: 'D4ZE heads' };

function claudeReply(res) {
  const look = looks.shift();
  const stop = look ? 'tool_use' : 'end_turn';
  const at = searched || look ? 1 : 0;
  const events = [
    {
      type: 'message_start',
      message: {
        id: 'msg_1',
        type: 'message',
        role: 'assistant',
        model: CLAUDE_MODEL,
        content: [],
        stop_reason: null,
        stop_sequence: null,
        usage: { input_tokens: 1, output_tokens: 1 },
      },
    },
    ...(look
      ? [
          {
            type: 'content_block_start',
            index: 0,
            content_block: {
              type: 'tool_use',
              id: `t${got.claude.length}`,
              name: call(look)[0],
              input: {},
            },
          },
          {
            type: 'content_block_delta',
            index: 0,
            delta: {
              type: 'input_json_delta',
              partial_json: JSON.stringify(call(look)[1]),
            },
          },
          { type: 'content_block_stop', index: 0 },
        ]
      : []),
    ...(searched
      ? [
          {
            type: 'content_block_start',
            index: 0,
            content_block: {
              type: 'server_tool_use',
              id: 's1',
              name: 'web_search',
              input: {},
            },
          },
          {
            type: 'content_block_delta',
            index: 0,
            delta: {
              type: 'input_json_delta',
              partial_json: '{"query":"D4ZE casting"}',
            },
          },
          { type: 'content_block_stop', index: 0 },
        ]
      : []),
    {
      type: 'content_block_start',
      index: at,
      content_block: { type: 'text', text: '', citations: null },
    },
    ...(searched
      ? [1, 2].map(() => ({
          type: 'content_block_delta',
          index: at,
          delta: {
            type: 'citations_delta',
            citation: { type: 'web_search_result_location', ...PAGE },
          },
        }))
      : []),
    {
      type: 'content_block_delta',
      index: at,
      delta: { type: 'text_delta', text: look ? '' : 'From Claude [R1]' },
    },
    { type: 'content_block_stop', index: at },
    {
      type: 'message_delta',
      delta: { stop_reason: stop, stop_sequence: null },
      usage: {
        output_tokens: 5,
        server_tool_use: {
          web_search_requests: searched ? 1 : 0,
          web_fetch_requests: 0,
        },
      },
    },
    { type: 'message_stop' },
  ];
  res.writeHead(200, { 'content-type': 'text/event-stream' });
  for (const e of events) {
    res.write(`event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`);
  }
  res.end();
}

function geminiReply(res) {
  const look = looks.shift();
  if (look) {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(
      JSON.stringify({
        id: 'i0',
        model: GEMINI_MODEL,
        status: 'requires_action',
        steps: [
          { type: 'thought', signature: 'keep-me' },
          {
            type: 'function_call',
            id: `g${got.gemini.length}`,
            name: call(look)[0],
            arguments: call(look)[1],
          },
        ],
      }),
    );
    return;
  }
  res.writeHead(200, { 'content-type': 'application/json' });
  res.end(
    JSON.stringify({
      id: 'i1',
      model: GEMINI_MODEL,
      status: 'completed',
      steps: [
        ...(searched
          ? [
              {
                type: 'google_search_call',
                id: 'g1',
                arguments: { queries: ['D4ZE casting'] },
              },
            ]
          : []),
        {
          type: 'model_output',
          content: [
            {
              type: 'text',
              text: 'From Gemini [R1]',
              annotations: searched ? [{ type: 'url_citation', ...PAGE }] : [],
            },
          ],
        },
      ],
    }),
  );
}

const servers = {};
const url = {};
before(async () => {
  for (const [name, reply] of [
    ['claude', claudeReply],
    ['gemini', geminiReply],
  ]) {
    servers[name] = createServer((req, res) => {
      let body = '';
      req.on('data', (d) => (body += d));
      req.on('end', () => {
        got[name].push({
          path: req.url,
          headers: req.headers,
          body: JSON.parse(body),
        });
        if (hang) return;
        const noSearch =
          name === 'gemini' && failSearch && body.includes('google_search');
        if (!fail[name] && !noSearch) return reply(res);
        const [status, message] = fail[name] ?? [429, QUOTA];
        res.writeHead(status, { 'content-type': 'application/json' });
        res.end(
          JSON.stringify({
            type: 'error',
            error: { type: 'error', code: status, message },
          }),
        );
      });
    });
    await new Promise((ok) => servers[name].listen(0, '127.0.0.1', ok));
    url[name] = `http://127.0.0.1:${servers[name].address().port}`;
  }
});
after(() => {
  for (const s of Object.values(servers)) {
    s.closeAllConnections();
    s.close();
  }
});
beforeEach(() => {
  got.claude = [];
  got.gemini = [];
  fail = {};
  hang = false;
  failSearch = false;
  searched = false;
  looks = [];
});

const loaded = [];
let closed = 0;
// A document of 30 pages with text, or a scanned one.
const fakeDocument = (url) => ({
  count: 30,
  text: (no) => (url.includes('scan') ? '' : `text of ${url} page ${no}`),
  image: async (no) => Buffer.from(`${url}#${no}`).toString('base64'),
  find: (terms) =>
    url.includes('scan')
      ? { hits: [], more: false, noText: 30 }
      : { hits: [{ page: 12, near: terms[0] }], more: false, noText: 0 },
  close: () => closed++,
});
const deps = {
  loadDocument: async (url) => {
    loaded.push(url);
    if (url.includes('broken')) throw new Error('gone');
    return fakeDocument(url);
  },
  loadPhoto: async (url) => {
    loaded.push(url);
    if (url.includes('broken')) throw new Error('gone');
    return Buffer.from(url).toString('base64');
  },
  keys: { claude: () => 'c-key', gemini: () => 'g-key' },
  clients: {
    claude: (apiKey) =>
      new Anthropic({ apiKey, baseURL: url.claude, maxRetries: 0 }),
    gemini: (apiKey) =>
      new GoogleGenAI({
        apiKey,
        httpOptions: { baseUrl: url.gemini },
      }),
  },
};
const ask = (provider, web = 'off', text = 'Do I have spare plugs?') => ({
  provider,
  web,
  records: '[R1] Oil filter',
  messages: [{ role: 'user', text }],
});

test('a question for Claude reaches Claude only', async () => {
  const r = await answer(ask('claude'), deps);
  assert.deepEqual(r, {
    provider: 'claude',
    text: 'From Claude [R1]',
    model: CLAUDE_MODEL,
    cut: false,
    web: { searches: 0, queries: [], sources: [], unavailable: false },
    photos: { seen: [], failed: [] },
    documents: { read: [], failed: [] },
    cost: 0.000104,
    tokens: { read: 1, written: 5 },
  });
  assert.equal(got.claude.length, 1);
  assert.equal(got.gemini.length, 0);
  assert.match(JSON.stringify(got.claude[0].body.system), /\[R1\] Oil filter/);
});

test('a question for Gemini reaches Gemini only, and is not stored', async () => {
  const r = await answer(ask('gemini'), deps);
  assert.equal(r.text, 'From Gemini [R1]');
  assert.equal(got.gemini.length, 1);
  assert.equal(got.claude.length, 0);
  assert.equal(got.gemini[0].body.store, false);
  assert.match(got.gemini[0].body.system_instruction, /\[R1\] Oil filter/);
});

for (const [status, message, said] of [
  [400, 'Your credit balance is too low', /no credit left/],
  [401, 'invalid x-api-key', /did not accept the key/],
  [429, 'rate limited', /limit is reached/],
  [500, 'server error', /could not be reached/],
  [529, 'overloaded', /could not be reached/],
]) {
  test(`Claude failing with ${status} never falls over to Gemini`, async () => {
    fail = { claude: [status, message] };
    await assert.rejects(answer(ask('claude'), deps), said);
    assert.equal(got.claude.length, 1);
    assert.equal(got.gemini.length, 0);
  });
}

test('Gemini failing is told, and Claude is not tried', async () => {
  fail = { gemini: [429, QUOTA] };
  await assert.rejects(answer(ask('gemini'), deps), /Gemini's limit/);
  assert.equal(got.claude.length, 0);
});

test('a Gemini key from a project with billing but no credit', async () => {
  fail = { gemini: [402, 'Your prepayment credits are depleted.'] };
  await assert.rejects(answer(ask('gemini', 'auto'), deps), (e) => {
    assert.match(e.message, /billing but no Gemini credit/);
    assert.equal(e.status, 402);
    return true;
  });
  assert.equal(got.gemini.length, 1);
  assert.equal(got.claude.length, 0);
});

for (const name of ['claude', 'gemini']) {
  test(`${name} that never answers is given up, and asked once`, async () => {
    hang = true;
    const t = Date.now();
    await assert.rejects(
      answer(ask(name), { ...deps, wait: 300 }),
      /took too long/,
    );
    assert.ok(Date.now() - t < 2000);
    assert.equal(got[name].length, 1);
    assert.equal(got[name === 'claude' ? 'gemini' : 'claude'].length, 0);
  });
}

test('an AI without a key says so; the other one still works', async () => {
  const keys = { claude: () => 'c-key', gemini: () => NO_KEY };
  await assert.rejects(
    answer(ask('gemini'), { ...deps, keys }),
    /Gemini is not set up yet/,
  );
  assert.equal(got.gemini.length + got.claude.length, 0);
  assert.equal((await answer(ask('claude'), { ...deps, keys })).cut, false);
});

test('no AI named, or an unknown one, is refused and sent nowhere', async () => {
  for (const p of [undefined, '', 'Gemini', 'auto', 'chatgpt']) {
    await assert.rejects(answer(ask(p), deps), /Pick Claude or Gemini/);
  }
  assert.equal(got.gemini.length + got.claude.length, 0);
});

test('a follow-up carries the chat, in order', async () => {
  const data = ask('gemini');
  data.messages.push(
    { role: 'assistant', text: 'Not recorded.' },
    { role: 'user', text: 'Which ones fit?' },
  );
  await answer(data, deps);
  assert.deepEqual(
    got.gemini[0].body.input.map((x) => [
      x.type,
      x.content[0].text.split('\n')[0],
    ]),
    [
      ['user_input', 'Do I have spare plugs?'],
      ['model_output', 'Not recorded.'],
      ['user_input', 'Which ones fit?'],
    ],
  );
  data.messages.pop();
  assert.throws(() => readRequest(data), /question is missing/);
});

test('only the owner, with a checked address, may ask', () => {
  const on = (email, email_verified = true) =>
    isOwner({ email, email_verified }, 'me@example.com, Other@example.com');
  assert.equal(on('Me@example.com'), true);
  assert.equal(on('other@example.com'), true);
  assert.equal(on('me@example.com', false), false);
  assert.equal(on('stranger@example.com'), false);
  assert.equal(isOwner({ email: '', email_verified: true }, ''), false);
  assert.equal(isOwner(undefined, 'me@example.com'), false);
});

test('web search: allowed in auto and on, absent when off, capped', async () => {
  for (const web of ['auto', 'on', 'off'])
    await answer(ask('claude', web), deps);
  const sent = got.claude.map((x) => x.body);
  assert.equal(sent[0].tools[0].max_uses, 3);
  assert.equal(sent[1].tools[0].type, 'web_search_20260318');
  assert.equal(sent[2].tools, undefined);
  const note = (b) => b.messages.at(-1).content;
  assert.match(note(sent[0]), /search only when this question needs/);
  assert.match(note(sent[1]), /asked for a web search/);
  assert.match(note(sent[2]), /Web search is off/);
  // The cached part is the same whatever the switch says.
  assert.deepEqual(sent[0].system, sent[2].system);
  assert.equal(got.gemini.length, 0);
  await assert.rejects(answer(ask('claude', ''), deps), /choice is missing/);
});

for (const name of ['claude', 'gemini']) {
  test(`${name}: what was searched and the pages used come back`, async () => {
    searched = true;
    const r = await answer(ask(name, 'auto'), deps);
    assert.deepEqual(r.web, {
      searches: 1,
      queries: ['D4ZE casting'],
      sources: [PAGE],
      unavailable: false,
    });
  });
}

test('a free Gemini key cannot search: asked again of Gemini, and said', async () => {
  failSearch = true;
  const r = await answer(ask('gemini', 'auto'), deps);
  assert.equal(r.text, 'From Gemini [R1]');
  assert.equal(r.web.unavailable, true);
  assert.equal(got.gemini.at(-1).body.tools, undefined);
  assert.equal(got.gemini.length, 2);
  assert.equal(got.claude.length, 0);
});

test('a refused search is not tried again with the next question', async () => {
  failSearch = true;
  const memo = {};
  await answer(ask('gemini', 'auto'), { ...deps, memo });
  for (const web of ['auto', 'on']) {
    got.gemini = [];
    const r = await answer(ask('gemini', web), { ...deps, memo });
    assert.equal(got.gemini.length, 1);
    assert.equal(r.web.unavailable, true);
  }
  memo.noSearchUntil = Date.now() - 1;
  got.gemini = [];
  failSearch = false;
  const r = await answer(ask('gemini', 'auto'), { ...deps, memo });
  assert.equal(r.web.unavailable, false);
});

test('a free Gemini key still looks at photos when the search is refused', async () => {
  failSearch = true;
  looks = [[40]];
  const r = await answer({ ...withPhotos('gemini'), web: 'auto' }, deps);
  assert.equal(r.web.unavailable, true);
  assert.deepEqual(r.photos.seen, [40]);
  assert.equal(got.gemini.length, 3);
  assert.equal(got.claude.length, 0);
});

const b64 = (x) => Buffer.from(x).toString('base64');
const withPhotos = (provider, attached = []) => ({
  ...ask(provider),
  photos: { 40: 'u40', 41: 'u41', 42: 'broken' },
  attached,
});

for (const name of ['claude', 'gemini']) {
  const other = name === 'claude' ? 'gemini' : 'claude';

  test(`${name}: photos he picked are sent, only there`, async () => {
    const r = await answer(withPhotos(name, [41]), deps);
    assert.deepEqual(r.photos, { seen: [41], failed: [] });
    assert.equal(got[name].length, 1);
    assert.match(JSON.stringify(got[name][0].body), new RegExp(b64('u41')));
    assert.doesNotMatch(
      JSON.stringify(got[name][0].body),
      new RegExp(b64('u40')),
    );
    assert.equal(got[other].length, 0);
  });

  test(`${name}: looks at photos by itself, only there`, async () => {
    looks = [[40, 42, 7], [41]];
    const r = await answer(withPhotos(name), deps);
    assert.deepEqual(r.photos, { seen: [40, 41], failed: [42] });
    assert.match(r.text, /^From/);
    assert.equal(r.cut, false);
    assert.equal(got[name].length, 3);
    const last = JSON.stringify(got[name].at(-1).body);
    assert.match(last, new RegExp(b64('u40')));
    assert.match(last, /R42 could not be opened/);
    assert.match(last, /R7 is not a photo/);
    // What was sent before is sent again unchanged, with more after it.
    const list = (x) => x.body.messages ?? x.body.input;
    const before = list(got[name][1]);
    assert.deepEqual(list(got[name][2]).slice(0, before.length), before);
    assert.equal(got[other].length, 0);
  });

  test(`${name}: at most 8 photos for a question, and it ends`, async () => {
    const data = ask(name);
    data.photos = Object.fromEntries(
      Array.from({ length: 30 }, (_, i) => [i + 1, `u${i}`]),
    );
    looks = Array.from({ length: 20 }, (_, i) => [i + 1]);
    await assert.rejects(answer(data, deps), /empty answer/);
    assert.equal(got[name].length, 8);
    looks = [Array.from({ length: 12 }, (_, i) => i + 1)];
    assert.equal((await answer(data, deps)).photos.seen.length, 8);
  });
}

test('a picked photo must be one of the listed ones', () => {
  assert.throws(
    () => readRequest({ ...withPhotos('claude'), attached: [99] }),
    /photos could not be read/,
  );
});

test('photos already sent to Claude are cached between rounds', async () => {
  looks = [[40]];
  await answer(withPhotos('claude'), deps);
  assert.equal(got.claude[0].body.cache_control, undefined);
  assert.deepEqual(got.claude[1].body.cache_control, { type: 'ephemeral' });
});

const withDocuments = (provider) => ({
  ...ask(provider),
  documents: { 50: 'manual', 51: 'scan', 52: 'broken' },
});

for (const name of ['claude', 'gemini']) {
  const other = name === 'claude' ? 'gemini' : 'claude';

  test(`${name}: finds and reads document pages, only there`, async () => {
    closed = 0;
    loaded.length = 0;
    looks = [
      ['find_in_document', { number: 50, words: ['oil filter'] }],
      ['read_document', { number: 50, pages: [12, 12, 99] }],
      ['find_in_document', { number: 51, words: ['oil filter'] }],
      ['read_document', { number: 52, pages: [1] }],
      ['read_document', { number: 7, pages: [1] }],
    ];
    const r = await answer(withDocuments(name), deps);
    assert.deepEqual(r.documents, {
      read: [{ no: 50, page: 12 }],
      failed: [52],
    });
    const last = JSON.stringify(got[name].at(-1).body);
    assert.match(last, /page 12: oil filter/);
    assert.match(last, /text of manual page 12/);
    assert.match(last, new RegExp(b64('manual#12')));
    assert.match(last, /has no page 99; it has 30/);
    assert.match(last, /It is scanned/);
    assert.match(last, /R52 could not be opened/);
    assert.match(last, /R7 is not a document/);
    assert.equal(got[other].length, 0);
    // Each is fetched once and closed again.
    assert.deepEqual(loaded, ['manual', 'scan', 'broken']);
    assert.equal(closed, 2);
  });

  test(`${name}: at most 10 pages, and told when to answer`, async () => {
    const all = Array.from({ length: 15 }, (_, i) => i + 1);
    looks = [['read_document', { number: 51, pages: all }]];
    const r = await answer(withDocuments(name), deps);
    assert.equal(r.documents.read.length, 10);
    assert.match(
      JSON.stringify(got[name].at(-1).body),
      /page 11 not shown: the limit is reached/,
    );
    got[name] = [];
    looks = all.map((n) => [
      'find_in_document',
      { number: 50, words: [`${n}`] },
    ]);
    looks = looks.slice(0, 7);
    assert.match((await answer(withDocuments(name), deps)).text, /^From/);
    assert.equal(got[name].length, 8);
    const told = got[name].map((x) =>
      JSON.stringify(x.body).includes('That was the last look'),
    );
    assert.deepEqual(told, [...Array(7).fill(false), true]);
  });

  test(`${name}: no document look-ups without documents`, async () => {
    await answer(ask(name), deps);
    assert.doesNotMatch(
      JSON.stringify(got[name][0].body.tools ?? []),
      /document/,
    );
  });
}

test('documents that are not links are refused', () => {
  for (const documents of [null, ['x'], { a: 'x' }, { 1: 2 }]) {
    assert.throws(
      () => readRequest({ ...ask('claude'), documents }),
      /documents could not be read/,
    );
  }
});

test('Claude gives an estimated cost, over all rounds', async () => {
  looks = [['find_in_document', { number: 50, words: ['x'] }]];
  const r = await answer(withDocuments('claude'), deps);
  // Two rounds of 1 token read and 5 written.
  assert.ok(Math.abs(r.cost - (2 * (4 + 5 * 20)) / 1e6) < 1e-9);
  assert.equal((await answer(ask('gemini'), deps)).cost, undefined);
});
