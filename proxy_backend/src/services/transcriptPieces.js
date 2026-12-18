// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
//
// The sentence for the backup translation (Transcribe + Translate + Polly).
//
// fix 17: a sentence is what Transcribe itself ends: one final result (IsPartial false). The proxy no longer
// cuts sentences of its own at punctuation in the partial results, and the webapp speaks each sentence at
// once, with no holding or joining.

const isPunctuation = (item) => item.Type === "punctuation";

/**
 * The average of Transcribe's 0-1 confidence score for each word, rounded to two places, or null when
 * Transcribe gave no score. Punctuation has no score of its own and is left out.
 */
function averageConfidence(words) {
  const scores = words.map((item) => item.Confidence).filter((score) => Number.isFinite(score));
  if (!scores.length) return null;
  return Math.round((scores.reduce((sum, score) => sum + score, 0) / scores.length) * 100) / 100;
}

/**
 * A final result as one sentence: { text, words, confidence, wholeSentence }, or null when it has no
 * words. The text is Transcribe's own transcript of the result. The word count and average confidence let
 * the webapp leave out the short "sentences" Transcribe makes of background noise.
 */
export function sentenceOf(result) {
  const alternative = result?.Alternatives?.[0];
  const text = (alternative?.Transcript ?? "").trim();
  const words = (alternative?.Items ?? []).filter((item) => !isPunctuation(item));
  if (!text || !words.length) return null;
  return { text, words: words.length, confidence: averageConfidence(words), wholeSentence: true };
}
