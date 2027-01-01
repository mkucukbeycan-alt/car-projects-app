// The in-app assistant's server part. It holds the Claude and Gemini keys
// (Google Secret Manager), so they are never in the app or the repository.
// Setup: README, "In-app assistant".
import Anthropic from '@anthropic-ai/sdk';
import { GoogleGenAI } from '@google/genai';
import { initializeApp } from 'firebase-admin/app';
import { logger } from 'firebase-functions';
import { defineSecret, defineString } from 'firebase-functions/params';
import { HttpsError, onCall } from 'firebase-functions/v2/https';

import { answer, AskError, isOwner } from './assistant.js';
import { documentLoader, viewPage } from './documents.js';
import { photoLoader } from './photos.js';

initializeApp();

// Where the app keeps its photos (lib/firebase_web.dart).
const BUCKET = 'diecast-inventory-72605.firebasestorage.app';

const claudeKey = defineSecret('ANTHROPIC_API_KEY');
const geminiKey = defineSecret('GEMINI_API_KEY');

// Anyone with a Google account can sign in to the app, so the assistant,
// which costs money, answers only these addresses (comma-separated).
const owners = defineString('ASSISTANT_OWNER_EMAILS');

const memo = {};

export const assistant = onCall(
  {
    region: 'europe-west1',
    secrets: [claudeKey, geminiKey],
    timeoutSeconds: 300,
    memory: '2GiB',
    maxInstances: 2,
    concurrency: 4,
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Sign in first.');
    }
    if (!isOwner(request.auth.token, owners.value())) {
      throw new HttpsError(
        'permission-denied',
        "The assistant is only for the garage's owner.",
      );
    }
    const loadDocument = documentLoader(request.auth.uid, BUCKET);
    // The app shows a page an answer names. This goes to no AI.
    if (request.data?.view) {
      try {
        return await viewPage(request.data.view, loadDocument);
      } catch {
        throw new HttpsError('not-found', 'This page could not be opened.');
      }
    }
    try {
      return await answer(request.data, {
        loadPhoto: photoLoader(request.auth.uid, BUCKET),
        loadDocument,
        memo,
        keys: {
          claude: () => claudeKey.value(),
          gemini: () => geminiKey.value(),
        },
        clients: {
          claude: (apiKey) => new Anthropic({ apiKey, maxRetries: 1 }),
          gemini: (apiKey) => new GoogleGenAI({ apiKey }),
        },
      });
    } catch (e) {
      if (!(e instanceof AskError)) throw e;
      // The reason only: never the question, the records or the answer.
      logger.warn('assistant', {
        provider: request.data?.provider === 'gemini' ? 'gemini' : 'claude',
        code: e.code,
        status: e.status ?? null,
        reason: e.message,
      });
      throw new HttpsError(e.code, e.message);
    }
  },
);
