// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
//
// The translated text as Amazon Polly input. Plain text unless the text needs reading hints, then SSML.
//
// fix 15: ID numbers are read digit by digit. Transcribe writes "four five six seven eight nine" as
// 456789, and Polly reads plain digits as one large number; the Hindi voice reads Arabic numerals in
// Indian English ("four lakh fifty-six thousand ..."). A run of 5 or more digits is wrapped in
// <say-as interpret-as="digits">, which "Spells out each digit individually, as in 1-2-3-4"
// (https://docs.aws.amazon.com/polly/latest/dg/say-as-tag.html; digits works with the neural and
// generative engines, https://docs.aws.amazon.com/polly/latest/dg/supportedtags.html). Devanagari digits
// are changed to 0-9, so the Hindi voice says them in English words too: "By default, Arabic numerals are
// read in Indian English" (https://docs.aws.amazon.com/polly/latest/dg/bilingual-voices.html). No
// LanguageCode is sent.
//
// fix 16: protected terms (protectedTerms.js) are spoken in a form Polly says clearly, "Ab Vee dot
// password reset dot com", and in English for a neural voice of another language (<lang>). "For
// generative voices, the <lang> tag can be used only around full sentences"
// (https://docs.aws.amazon.com/polly/latest/dg/lang-tag.html), so they get no <lang> and keep their own
// accent. The Hindi voice is bilingual and already reads Latin script in Indian English.
import { findProtectedTerms } from "./protectedTerms.js";

// The fewest digits read one by one. Shorter numbers ("3 people", "2024") are read normally.
export const DIGITS_MIN_LENGTH = 5;

// One or more digit groups, each separated by a single space or hyphen: 456789, 456 789, 555-123-4567.
const DIGIT_SEQUENCE = /\d+(?:[ -]\d+)*/g;
// A digit next to these is part of an amount, decimal, time or date (1,500  3.50  8:30  09/06/1988),
// which is read normally.
const NUMBER_JOINERS = /[.,:/]/;

const SPOKEN_TERMS = {
  "abbvie.passwordreset.com": "Ab Vee dot password reset dot com",
  "passwordreset.com": "password reset dot com",
  abbvie: "Ab Vee",
};

const escapeSsml = (text) =>
  text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&apos;");

/** Devanagari digits (U+0966-U+096F) as 0-9. */
export const toArabicDigits = (text) => String(text ?? "").replace(/[०-९]/g, (d) => String(d.charCodeAt(0) - 0x0966));

/** How a protected term is said: the fixed forms, or a web address's labels joined with " dot ". */
export function spokenTerm(term) {
  const lower = term.toLowerCase();
  return SPOKEN_TERMS[lower] ?? lower.split(".").join(" dot ");
}

/** The digit sequences of 5 or more digits that are not part of an amount, decimal, time or date. */
function digitRuns(text) {
  const runs = [];
  for (const match of text.matchAll(DIGIT_SEQUENCE)) {
    const start = match.index;
    const end = start + match[0].length;
    const before = text.slice(Math.max(0, start - 2), start);
    const after = text.slice(end, end + 2);
    const joinedBefore = before.length === 2 && NUMBER_JOINERS.test(before[1]) && /\d/.test(before[0]);
    const joinedAfter = after.length === 2 && NUMBER_JOINERS.test(after[0]) && /\d/.test(after[1]);
    if (joinedBefore || joinedAfter) continue;
    if (match[0].replace(/\D/g, "").length < DIGITS_MIN_LENGTH) continue;
    runs.push({ start, end, groups: match[0].split(/[ -]/) });
  }
  return runs;
}

const digitsSsml = (groups) => groups.map((group) => `<say-as interpret-as="digits">${group}</say-as>`).join(" ");

/** SSML for text with no protected terms: digit runs wrapped, the rest escaped. */
function plainPartSsml(text, runs) {
  let out = "";
  let at = 0;
  for (const run of runs) {
    out += escapeSsml(text.slice(at, run.start)) + digitsSsml(run.groups);
    at = run.end;
  }
  return out + escapeSsml(text.slice(at));
}

/**
 * The Polly input for a translation: { text, textType } with textType "ssml" or "text". Plain text when
 * nothing needs a reading hint.
 * @param {string} translatedText
 * @param {{engine: string, targetLanguageCode: string}} voice  the Polly engine and the Translate target
 */
export function toSpeechInput(translatedText, { engine, targetLanguageCode }) {
  const text = toArabicDigits(translatedText);
  const terms = findProtectedTerms(text);
  const parts = [];
  let at = 0;
  for (const term of [...terms, { start: text.length, end: text.length, text: null }]) {
    const plain = text.slice(at, term.start);
    parts.push({ plain, runs: digitRuns(plain) });
    if (term.text) parts.push({ term: term.text });
    at = term.end;
  }
  if (!terms.length && !parts.some((part) => part.runs?.length)) return { text, textType: "text" };

  const language = String(targetLanguageCode || "").toLowerCase().split("-")[0];
  const inEnglish = engine === "neural" && language !== "en" && language !== "hi";
  const ssml = parts
    .map((part) => {
      if (part.plain != null) return plainPartSsml(part.plain, part.runs);
      const spoken = escapeSsml(spokenTerm(part.term));
      return inEnglish ? `<lang xml:lang="en-US">${spoken}</lang>` : spoken;
    })
    .join("");
  return { text: `<speak>${ssml}</speak>`, textType: "ssml" };
}
