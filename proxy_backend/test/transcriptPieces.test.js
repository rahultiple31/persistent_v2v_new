// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
import { test } from "node:test";
import assert from "node:assert/strict";
import { sentenceOf } from "../src/services/transcriptPieces.js";

/**
 * A final Transcribe result from "word word, word." notation. `confidence` is given to every word, or one
 * score per word (punctuation gets none, as from Transcribe).
 */
function result(text, { confidence } = {}) {
  const tokens = text.match(/[^\s.,!?。、]+|[.,!?。、]/g) ?? [];
  let word = 0;
  const Items = tokens.map((Content) => {
    const punctuation = /^[.,!?。、]$/.test(Content);
    const score = punctuation || confidence == null ? undefined : Array.isArray(confidence) ? confidence[word++] : confidence;
    return { Content, Type: punctuation ? "punctuation" : "pronunciation", ...(score == null ? {} : { Confidence: score }) };
  });
  return { ResultId: "r1", IsPartial: false, Alternatives: [{ Transcript: text, Items }] };
}

test("sentence: fix 17: a final result is one sentence, with Transcribe's own text, not cut at punctuation", () => {
  assert.deepEqual(sentenceOf(result("Thank you for calling, how can I help? I can check that.", { confidence: 0.9 })), {
    text: "Thank you for calling, how can I help? I can check that.",
    words: 12,
    confidence: 0.9,
    wholeSentence: true,
  });
});

test("sentence: word count and average confidence leave punctuation out", () => {
  // Two words with scores 0.2 and 0.5; the full stop has no score and does not count.
  assert.deepEqual(sentenceOf(result("The end.", { confidence: [0.2, 0.5] })), { text: "The end.", words: 2, confidence: 0.35, wholeSentence: true });
});

test("sentence: confidence is null when Transcribe gives no scores", () => {
  assert.equal(sentenceOf(result("ok thanks")).confidence, null);
});

test("sentence: a result with no words or no text gives none", () => {
  assert.equal(sentenceOf({ IsPartial: false, Alternatives: [{ Transcript: "no items" }] }), null);
  assert.equal(sentenceOf(result(".")), null);
  assert.equal(sentenceOf({ IsPartial: false, Alternatives: [] }), null);
  assert.equal(sentenceOf(undefined), null);
});
