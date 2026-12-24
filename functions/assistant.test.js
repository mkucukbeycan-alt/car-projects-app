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
let failSearch = false; // Gemini refuses requests with the search tool
let searched = false; // the AI answers after a web search
const PAGE = { url: 'https://parts.example/d4ze', title: 'D4ZE heads' };

function claudeReply(res) {
  const at = searched ? 1 : 0;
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
      delta: { type: 'text_delta', text: 'From Claude [R1]' },
    },
    { type: 'content_block_stop', index: at },
    {
      type: 'message_delta',
      delta: { stop_reason: 'end_turn', stop_sequence: null },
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
        const noSearch =
          name === 'gemini' && failSearch && JSON.parse(body).tools;
        if (!fail[name] && !noSearch) return reply(res);
        const [status, message] = fail[name] ?? [400, 'search not available'];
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
  failSearch = false;
  searched = false;
});

const deps = {
  keys: { claude: () => 'c-key', gemini: () => 'g-key' },
  clients: {
    claude: (apiKey) =>
      new Anthropic({ apiKey, baseURL: url.claude, maxRetries: 0 }),
    gemini: (apiKey) =>
      new GoogleGenAI({
        apiKey,
        httpOptions: { baseUrl: url.gemini, retryOptions: { attempts: 1 } },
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
  fail = { gemini: [429, 'quota'] };
  await assert.rejects(answer(ask('gemini'), deps), /Gemini's limit/);
  assert.equal(got.claude.length, 0);
});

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
  for (const web of ['auto', 'on', 'off']) await answer(ask('claude', web), deps);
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
  assert.equal(got.claude.length, 0);
});
