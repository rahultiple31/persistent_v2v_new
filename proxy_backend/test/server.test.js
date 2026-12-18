// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
import { test } from "node:test";
import assert from "node:assert/strict";
import { WebSocket } from "ws";
import { CLOSE_CODES } from "../src/server.js";
import {
  USER2_STUB,
  USER1_STUB,
  auth,
  end,
  fakeBedrock,
  fakePolly,
  fakeTranslate,
  novaEvent,
  runClient,
  start,
  startTestServer,
  testConfig,
} from "./helpers.js";

const postFallback = (url, body, { bearer = USER1_STUB, contentType = "application/json" } = {}) =>
  fetch(`${url}/api/fallback`, {
    method: "POST",
    headers: { "Content-Type": contentType, ...(bearer ? { Authorization: `Bearer ${bearer}` } : {}) },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });

test("health check reports ok, and draining during shutdown", async () => {
  const server = await startTestServer();
  const res = await fetch(`${server.httpUrl}/healthz`);
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("cache-control"), "no-store");
  assert.deepEqual(await res.json(), { status: "ok" });
  assert.equal((await fetch(`${server.httpUrl}/nope`)).status, 404);
  await server.close();
});

test("rejects a WebSocket upgrade from a disallowed origin", async () => {
  const server = await startTestServer();
  await assert.rejects(runClient(server.wsUrl, [], { origin: "https://evil.example.com" }), /Unexpected server response: 403/);
  await server.close();
});

test("closes with 4401 when the first frame is not a valid auth message", async () => {
  const server = await startTestServer();
  assert.equal((await runClient(server.wsUrl, [auth("forged.token")])).code, CLOSE_CODES.UNAUTHORIZED);
  assert.equal((await runClient(server.wsUrl, [start("nova")])).code, CLOSE_CODES.UNAUTHORIZED);
  await server.close();
});

test("closes with 4401 when no auth frame arrives in time", async () => {
  const server = await startTestServer({ config: testConfig({ AUTH_TIMEOUT_MS: "50" }) });
  assert.equal((await runClient(server.wsUrl, [])).code, CLOSE_CODES.UNAUTHORIZED);
  await server.close();
});

test("Nova: pipelined auth + start + events are relayed in order, then the stream ends cleanly", async () => {
  const bedrock = fakeBedrock();
  const server = await startTestServer({ clients: { bedrock } });
  const events = [novaEvent("sessionStart", { n: 1 }), novaEvent("audioInput", { content: "AAAA" }), novaEvent("sessionEnd")];
  const { messages, code } = await runClient(server.wsUrl, [auth(), start("nova"), ...events, end()]);

  assert.equal(code, CLOSE_CODES.NORMAL);
  assert.deepEqual(messages[0], { type: "ready" });
  assert.deepEqual(
    messages.slice(1, -1).map((m) => m.binary.toString()),
    events.map((e) => e.toString()),
  );
  assert.deepEqual(messages.at(-1), { type: "end" });
  // The model comes from server configuration, not the client.
  assert.equal(bedrock.commands[0].input.modelId, "amazon.nova-2-sonic-v1:0");
  await server.close();
});

test("Nova: a disallowed event is rejected with 4400", async () => {
  const server = await startTestServer();
  const { messages, code } = await runClient(server.wsUrl, [auth(), start("nova"), novaEvent("toolResult")]);
  assert.equal(code, CLOSE_CODES.BAD_REQUEST);
  assert.equal(messages.find((m) => m.type === "error").code, "invalidEvent");
  await server.close();
});

test("Nova: an upstream failure is reported without leaking AWS details", async () => {
  const denied = Object.assign(new Error("User: arn:aws:sts::123456789012:assumed-role/TaskRole is not authorized"), {
    name: "AccessDeniedException",
  });
  const server = await startTestServer({ clients: { bedrock: fakeBedrock({ failWith: denied }) } });
  const { messages, code } = await runClient(server.wsUrl, [auth(), start("nova")]);
  assert.equal(code, CLOSE_CODES.INTERNAL_ERROR);
  assert.deepEqual(messages, [{ type: "error", code: "accessDeniedException", message: "The upstream AWS request failed" }]);
  await server.close();
});

test("Transcribe: relays final transcripts, not partial results, and validates start parameters", async () => {
  const server = await startTestServer();
  const audio = [Buffer.alloc(3200), Buffer.alloc(1600)];
  const { messages, code } = await runClient(server.wsUrl, [
    auth(),
    start("transcribe", { languageCode: "es-US", sampleRate: 16000 }),
    ...audio,
    end(),
  ]);
  assert.equal(code, CLOSE_CODES.NORMAL);
  assert.deepEqual(messages, [
    { type: "ready" },
    { type: "transcript", text: "final 1 3200" },
    { type: "transcript", text: "final 2 1600" },
    { type: "end" },
  ]);

  const bad = await runClient(server.wsUrl, [auth(), start("transcribe", { languageCode: "es", sampleRate: 16000 })]);
  assert.equal(bad.code, CLOSE_CODES.BAD_REQUEST);
  await server.close();
});

test("Transcribe: fix 17: partial results send nothing; each final result is one sentence, then its transcript", async () => {
  const item = (Content, Stable) => ({ Content, Type: Content === "." || Content === "?" ? "punctuation" : "pronunciation", Stable });
  const words = ["Thank", "you", "for", "calling", ".", "How", "can", "I", "help", "?"];
  const transcribe = {
    async send(command) {
      const audio = command.input.AudioStream[Symbol.asyncIterator]();
      await audio.next();
      return {
        TranscriptResultStream: (async function* () {
          const partial = (stable) => ({ ResultId: "r1", IsPartial: true, Alternatives: [{ Items: words.map((w, i) => item(w, i < stable)) }] });
          yield { TranscriptEvent: { Transcript: { Results: [partial(3)] } } };
          yield { TranscriptEvent: { Transcript: { Results: [partial(6)] } } };
          yield {
            TranscriptEvent: {
              Transcript: { Results: [{ ResultId: "r1", IsPartial: false, Alternatives: [{ Transcript: "Thank you for calling. How can I help?", Items: words.map((w) => item(w)) }] }] },
            },
          };
          for (let event = await audio.next(); !event.done; event = await audio.next());
        })(),
      };
    },
  };
  const server = await startTestServer({ clients: { transcribe } });
  const { messages } = await runClient(server.wsUrl, [auth(), start("transcribe", { languageCode: "en-US", sampleRate: 16000 }), Buffer.alloc(3200), end()]);
  // Stable words up to a full stop in the partial results are not cut off: the sentence is Transcribe's.
  assert.deepEqual(messages, [
    { type: "ready" },
    { type: "piece", text: "Thank you for calling. How can I help?", words: 8, confidence: null, wholeSentence: true },
    { type: "transcript", text: "Thank you for calling. How can I help?" },
    { type: "end" },
  ]);
  await server.close();
});

test("Transcribe: fix 16: known mis-writes are corrected in the pieces and transcripts sent to the webapp", async () => {
  const item = (Content) => ({ Content, Type: Content === "." ? "punctuation" : "pronunciation" });
  const words = ["Welcome", "to", "AV", "helpdesk", "."];
  const transcribe = {
    async send(command) {
      const audio = command.input.AudioStream[Symbol.asyncIterator]();
      await audio.next();
      return {
        TranscriptResultStream: (async function* () {
          yield {
            TranscriptEvent: {
              Transcript: { Results: [{ ResultId: "r1", IsPartial: false, Alternatives: [{ Transcript: "Welcome to AV helpdesk.", Items: words.map(item) }] }] },
            },
          };
          for (let event = await audio.next(); !event.done; event = await audio.next());
        })(),
      };
    },
  };
  const server = await startTestServer({ clients: { transcribe } });
  const { messages } = await runClient(server.wsUrl, [auth(), start("transcribe", { languageCode: "en-US", sampleRate: 16000 }), Buffer.alloc(3200), end()]);
  assert.deepEqual(messages, [
    { type: "ready" },
    { type: "piece", text: "Welcome to AbbVie helpdesk.", words: 4, confidence: null, wholeSentence: true },
    { type: "transcript", text: "Welcome to AbbVie helpdesk." },
    { type: "end" },
  ]);
  await server.close();
});

test("Transcribe: 'ready' only arrives once audio flows, so clients must send audio before waiting for it", async () => {
  const server = await startTestServer();
  const ws = new WebSocket(server.wsUrl, { origin: "https://app.example.com" });
  const messages = [];
  ws.on("message", (data) => messages.push(JSON.parse(data.toString())));
  await new Promise((resolve) => ws.on("open", resolve));
  ws.send(auth());
  ws.send(start("transcribe", { languageCode: "en-US", sampleRate: 16000 }));

  await new Promise((resolve) => setTimeout(resolve, 200));
  assert.deepEqual(messages, [], "no ready before any audio");

  ws.send(Buffer.alloc(3200), { binary: true });
  await new Promise((resolve) => setTimeout(resolve, 200));
  assert.deepEqual(messages.slice(0, 2), [{ type: "ready" }, { type: "transcript", text: "final 1 3200" }]);
  ws.close();
  await server.close();
});

/**
 * A Transcribe client whose first `failures` streams end with `error` after transcribing one chunk; later
 * streams transcribe every chunk until the audio ends.
 */
function transcribeFailingWith(error, failures) {
  return {
    commands: [],
    async send(command) {
      this.commands.push(command);
      const attempt = this.commands.length;
      const audio = command.input.AudioStream[Symbol.asyncIterator]();
      const first = await audio.next();
      const final = (event) => ({
        TranscriptEvent: { Transcript: { Results: [{ IsPartial: false, Alternatives: [{ Transcript: `stream ${attempt} ${event.value.AudioEvent.AudioChunk.length}` }] }] } },
      });
      return {
        TranscriptResultStream: (async function* () {
          if (attempt <= failures) {
            yield final(first);
            throw error;
          }
          for (let event = first; !event.done; event = await audio.next()) yield final(event);
        })(),
      };
    },
  };
}

const expiredToken = () => Object.assign(new Error("The security token included in the request is expired"), { name: "BadRequestException" });

test("Transcribe: a stream whose credentials expire is reopened on the same connection, without losing audio", async () => {
  const transcribe = transcribeFailingWith(expiredToken(), 1);
  const server = await startTestServer({ clients: { transcribe } });
  const { messages, code } = await runClient(server.wsUrl, [
    auth(),
    start("transcribe", { languageCode: "en-US", sampleRate: 16000 }),
    Buffer.alloc(3200),
    Buffer.alloc(1600),
    Buffer.alloc(800),
    end(),
  ]);
  assert.equal(code, CLOSE_CODES.NORMAL);
  assert.deepEqual(messages, [
    { type: "ready" },
    { type: "transcript", text: "stream 1 3200" },
    { type: "transcript", text: "stream 2 1600" },
    { type: "transcript", text: "stream 2 800" },
    { type: "end" },
  ]);
  assert.equal(transcribe.commands.length, 2);
  await server.close();
});

test("Transcribe: other errors still end the stream, and expired credentials are retried at most twice", async () => {
  const other = Object.assign(new Error("Your request timed out because no new audio was received for 15 seconds."), { name: "BadRequestException" });
  const server = await startTestServer({ clients: { transcribe: transcribeFailingWith(other, 1) } });
  const chunks = [Buffer.alloc(3200), Buffer.alloc(1600)];
  const failed = await runClient(server.wsUrl, [auth(), start("transcribe", { languageCode: "en-US", sampleRate: 16000 }), ...chunks]);
  assert.equal(failed.code, CLOSE_CODES.INTERNAL_ERROR);
  assert.deepEqual(failed.messages.at(-1), { type: "error", code: "badRequestException", message: other.message });
  await server.close();

  const transcribe = transcribeFailingWith(expiredToken(), 5);
  const capped = await startTestServer({ clients: { transcribe } });
  const result = await runClient(capped.wsUrl, [
    auth(),
    start("transcribe", { languageCode: "en-US", sampleRate: 16000 }),
    Buffer.alloc(3200),
    Buffer.alloc(1600),
    Buffer.alloc(800),
    Buffer.alloc(400),
  ]);
  assert.equal(transcribe.commands.length, 3);
  assert.equal(result.code, CLOSE_CODES.INTERNAL_ERROR);
  assert.equal(result.messages.at(-1).code, "badRequestException");
  await capped.close();
});

const VOCABULARY = "v2v-dev-en-US-terms";
const vocabularyConfig = () => testConfig({ TRANSCRIBE_VOCABULARY_EN_US: VOCABULARY });

test("Transcribe: fix 16: the custom vocabulary is sent only for en-US, and only when it is set", async () => {
  const run = async (config, languageCode) => {
    const transcribe = transcribeFailingWith(null, 0);
    const server = await startTestServer({ config, clients: { transcribe } });
    await runClient(server.wsUrl, [auth(), start("transcribe", { languageCode, sampleRate: 16000 }), Buffer.alloc(3200), end()]);
    await server.close();
    return transcribe.commands[0].input.VocabularyName;
  };
  assert.equal(await run(vocabularyConfig(), "en-US"), VOCABULARY);
  assert.equal(await run(vocabularyConfig(), "es-US"), undefined);
  assert.equal(await run(testConfig(), "en-US"), undefined);
});

const vocabularyError = () =>
  Object.assign(new Error("The requested vocabulary couldn't be found. Check the vocabulary name and try your request again."), {
    name: "BadRequestException",
  });

test("Transcribe: fix 16: a stream that ends because of the vocabulary is reopened once without it", async () => {
  const transcribe = transcribeFailingWith(vocabularyError(), 2);
  const server = await startTestServer({ config: vocabularyConfig(), clients: { transcribe } });
  const { messages, code } = await runClient(server.wsUrl, [
    auth(),
    start("transcribe", { languageCode: "en-US", sampleRate: 16000 }),
    Buffer.alloc(3200),
    Buffer.alloc(1600),
    Buffer.alloc(800),
  ]);
  // Without the vocabulary the same error is not retried again: the second stream's failure ends it.
  assert.equal(transcribe.commands.length, 2);
  assert.equal(transcribe.commands[0].input.VocabularyName, VOCABULARY);
  assert.equal(transcribe.commands[1].input.VocabularyName, undefined);
  assert.deepEqual(messages.slice(0, 3), [
    { type: "ready" },
    { type: "transcript", text: "stream 1 3200" },
    { type: "transcript", text: "stream 2 1600" },
  ]);
  assert.equal(code, CLOSE_CODES.INTERNAL_ERROR);
  await server.close();
});

test("Transcribe: fix 16: a stream that cannot open because of the vocabulary is opened without it", async () => {
  const transcribe = {
    commands: [],
    async send(command) {
      this.commands.push(command);
      if (command.input.VocabularyName) throw vocabularyError();
      return transcribeFailingWith(null, 0).send.call({ commands: [] }, command);
    },
  };
  const server = await startTestServer({ config: vocabularyConfig(), clients: { transcribe } });
  const { messages, code } = await runClient(server.wsUrl, [
    auth(),
    start("transcribe", { languageCode: "en-US", sampleRate: 16000 }),
    Buffer.alloc(3200),
    end(),
  ]);
  assert.equal(code, CLOSE_CODES.NORMAL);
  assert.equal(transcribe.commands.length, 2);
  assert.deepEqual(messages, [{ type: "ready" }, { type: "transcript", text: "stream 1 3200" }, { type: "end" }]);
  await server.close();
});

test("enforces the per-user connection limit", async () => {
  const server = await startTestServer({ config: testConfig({ MAX_CONNECTIONS_PER_USER: "1" }) });
  const first = new WebSocket(server.wsUrl, { origin: "https://app.example.com" });
  await new Promise((resolve) => first.on("open", resolve));
  first.send(auth());
  await new Promise((resolve) => setTimeout(resolve, 50));

  assert.equal((await runClient(server.wsUrl, [auth()])).code, CLOSE_CODES.TOO_MANY_CONNECTIONS);
  // A different user is unaffected.
  const other = await runClient(server.wsUrl, [auth(USER2_STUB), start("nova"), end()]);
  assert.equal(other.code, CLOSE_CODES.NORMAL);
  first.close();
  await server.close();
});

test("shutdown moves idle pooled sockets off the task with 1012", async () => {
  const server = await startTestServer();
  const pooled = runClient(server.wsUrl, [auth()]);
  await new Promise((resolve) => setTimeout(resolve, 50));
  await server.close();
  assert.equal((await pooled).code, CLOSE_CODES.SERVICE_RESTART);
});

test("fallback: requires a valid bearer token", async () => {
  const server = await startTestServer();
  const body = { text: "hello", sourceLanguageCode: "en", targetLanguageCode: "es" };
  assert.equal((await postFallback(server.httpUrl, body, { bearer: null })).status, 401);
  assert.equal((await postFallback(server.httpUrl, body, { bearer: "forged.token" })).status, 401);
  await server.close();
});

test("fallback: translates and synthesises, or returns text only when Polly fails", async () => {
  const body = { text: "hello", sourceLanguageCode: "en", targetLanguageCode: "es", voiceId: "Lupe", engine: "neural" };
  let server = await startTestServer();
  let res = await postFallback(server.httpUrl, body);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { translatedText: "[es] hello", audio: Buffer.from([1, 2, 3]).toString("base64"), audioError: false });
  await server.close();

  server = await startTestServer({ clients: { polly: fakePolly({ fail: true }) } });
  res = await postFallback(server.httpUrl, body);
  assert.deepEqual(await res.json(), { translatedText: "[es] hello", audio: null, audioError: true });
  await server.close();
});

test("fallback: 502 when Translate fails; 400/413/415 for bad requests; 429 when rate limited", async () => {
  const body = { text: "hello", sourceLanguageCode: "en", targetLanguageCode: "es" };
  let server = await startTestServer({ clients: { translate: fakeTranslate({ fail: true }) } });
  assert.equal((await postFallback(server.httpUrl, body)).status, 502);
  await server.close();

  server = await startTestServer({ config: testConfig({ FALLBACK_REQUESTS_PER_MINUTE: "3" }) });
  assert.equal((await postFallback(server.httpUrl, { ...body, sourceLanguageCode: "english" })).status, 400);
  assert.equal((await postFallback(server.httpUrl, { ...body, text: "x".repeat(20_000) })).status, 413);
  assert.equal((await postFallback(server.httpUrl, "hello", { contentType: "text/plain" })).status, 415);
  assert.equal((await postFallback(server.httpUrl, body)).status, 429);
  await server.close();
});

/** Translate and Polly fakes that keep the commands they were sent. */
function recordingClients({ pollyFails = () => false } = {}) {
  const translate = fakeTranslate();
  const translateCommands = [];
  const polly = fakePolly();
  const pollyCommands = [];
  return {
    translateCommands,
    pollyCommands,
    clients: {
      translate: {
        async send(command) {
          translateCommands.push(command.input);
          return translate.send(command);
        },
      },
      polly: {
        async send(command) {
          pollyCommands.push(command.input);
          if (pollyFails(command.input)) throw Object.assign(new Error("Invalid SSML request"), { name: "InvalidSsmlException" });
          return polly.send(command);
        },
      },
    },
  };
}

test("fallback: fix 16: protected terms are corrected and marked do-not-translate; the reply has no tags", async () => {
  const rec = recordingClients();
  const server = await startTestServer({ clients: rec.clients });
  const res = await postFallback(server.httpUrl, {
    text: "Please go to abbvie dot password reset dot com & sign in",
    sourceLanguageCode: "en",
    targetLanguageCode: "es",
    voiceId: "Lupe",
    engine: "generative",
  });
  assert.equal(res.status, 200);
  assert.equal(rec.translateCommands[0].Text, 'Please go to <span translate="no">AbbVie.passwordreset.com</span> &amp; sign in');
  const body = await res.json();
  assert.equal(body.translatedText, "[es] Please go to AbbVie.passwordreset.com & sign in");
  assert.equal(rec.pollyCommands[0].TextType, "ssml");
  assert.equal(rec.pollyCommands[0].Text, "<speak>[es] Please go to Ab Vee dot password reset dot com &amp; sign in</speak>");
  await server.close();
});

test("fallback: plain text goes to Translate and Polly as before when nothing needs a hint", async () => {
  const rec = recordingClients();
  const server = await startTestServer({ clients: rec.clients });
  await postFallback(server.httpUrl, { text: "Your total is $1,500", sourceLanguageCode: "en", targetLanguageCode: "es", voiceId: "Lupe", engine: "neural" });
  assert.equal(rec.translateCommands[0].Text, "Your total is $1,500");
  assert.equal(rec.pollyCommands[0].Text, "[es] Your total is $1,500");
  assert.equal("TextType" in rec.pollyCommands[0], false);
  await server.close();
});

test("fallback: fix 15: an ID number goes to Polly as SSML, and as plain text again if Polly rejects the SSML", async () => {
  const body = { text: "My ID is 456789", sourceLanguageCode: "en", targetLanguageCode: "hi", voiceId: "Kajal", engine: "neural" };
  let rec = recordingClients();
  let server = await startTestServer({ clients: rec.clients });
  let res = await postFallback(server.httpUrl, body);
  assert.equal(rec.pollyCommands.length, 1);
  assert.equal(rec.pollyCommands[0].TextType, "ssml");
  assert.match(rec.pollyCommands[0].Text, /<say-as interpret-as="digits">456789<\/say-as>/);
  assert.equal("LanguageCode" in rec.pollyCommands[0], false);
  assert.equal((await res.json()).audioError, false);
  await server.close();

  rec = recordingClients({ pollyFails: (input) => input.TextType === "ssml" });
  const warnings = [];
  const logger = { debug() {}, info() {}, error() {}, warn: (msg, fields) => warnings.push({ msg, fields }) };
  server = await startTestServer({ clients: rec.clients, logger });
  res = await postFallback(server.httpUrl, body);
  assert.equal(rec.pollyCommands.length, 2);
  assert.deepEqual(rec.pollyCommands[1], { Text: "[hi] My ID is 456789", OutputFormat: "mp3", VoiceId: "Kajal", Engine: "neural" });
  assert.deepEqual(await res.json(), { translatedText: "[hi] My ID is 456789", audio: Buffer.from([1, 2, 3]).toString("base64"), audioError: false });
  const warning = warnings.find((w) => w.msg === "polly ssml failed, retried as plain text");
  assert.deepEqual(warning.fields, { userId: "user-1", voiceId: "Kajal", engine: "neural", errorName: "InvalidSsmlException" });
  await server.close();
});

test("fallback: fix 16: a protected term Translate changed is logged as a count, without text", async () => {
  const warnings = [];
  const logger = { debug() {}, info() {}, error() {}, warn: (msg, fields) => warnings.push({ msg, fields }) };
  const translate = { send: async () => ({ TranslatedText: "Vaya a Abbvie" }) };
  const server = await startTestServer({ clients: { translate }, logger });
  const res = await postFallback(server.httpUrl, { text: "Go to AbbVie", sourceLanguageCode: "en", targetLanguageCode: "es" });
  assert.equal((await res.json()).translatedText, "Vaya a Abbvie");
  assert.deepEqual(warnings, [{ msg: "translate changed protected terms", fields: { userId: "user-1", terms: 1, missing: 1 } }]);
  await server.close();
});
