// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
//
// fix 16: names and web addresses that must reach the listener exactly as written. Amazon Transcribe can
// write them as separate words, Amazon Translate can translate them, and Amazon Polly reads an address
// as one unclear word.
//
// Three steps, all here except the speaking (speechText.js):
//  1. correctMisWrites: the ways Transcribe is known to write the terms, put back to the real spelling.
//  2. findProtectedTerms: where the terms are in the text.
//  3. wrapForTranslate / unwrapTranslated: the terms are marked do-not-translate for Amazon Translate
//     (<span translate="no">: "You can use do-not-translate with the real-time API operations
//     (TranslateText ...)", https://docs.aws.amazon.com/translate/latest/dg/customizing-translations-tags.html),
//     and the marks removed afterwards.

// Order matters: the whole address first, so its parts are not corrected on their own. Case-insensitive.
// "Abby" is deliberately not mapped to AbbVie: it is a real name. Add rules only after a test call shows
// another mis-write. The first two also join an address split by a sentence cut and joined again with a
// space ("AbbVie. passwordreset.com").
const MIS_WRITES = [
  [/\bab+\s*v(?:ie|ee|y|i)\s*(?:\.|dot)\s*password\s*-?\s*reset\s*(?:\.|dot)\s*com\b/gi, "AbbVie.passwordreset.com"],
  [/\bpassword\s*-?\s*reset\s*(?:\.|dot)\s*com\b/gi, "passwordreset.com"],
  [/\babb\s?vie\b/gi, "AbbVie"],
  // Test call 2026-12-17: "Welcome to AbbVie helpdesk" was written "Welcome to AV helpdesk". Only before
  // help desk / helpline / service desk, because "AV" on its own is a real abbreviation (audio-visual).
  [/\bA\.?\s?V\b\.?(?=\s*(?:help\s*-?\s*(?:desk|line)|service\s*-?\s*desk)\b)/gi, "AbbVie"],
];

// The fixed terms, longest first.
export const PROTECTED_TERMS = ["AbbVie.passwordreset.com", "passwordreset.com", "AbbVie"];

const escapeRegExp = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const FIXED_TERM_PATTERNS = PROTECTED_TERMS.map((term) => new RegExp(`\\b${escapeRegExp(term)}\\b`, "gi"));
// Anything that looks like a web address.
export const WEB_ADDRESS = /\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|net|org|gov|edu|io|co|us)\b/gi;

/** The text with the known mis-writes of the protected terms corrected. */
export function correctMisWrites(text) {
  return MIS_WRITES.reduce((out, [pattern, replacement]) => out.replace(pattern, replacement), String(text ?? ""));
}

/**
 * The protected terms in the text, in order: [{ start, end, text }]. Where matches overlap, the longest
 * wins ("AbbVie.passwordreset.com", not "AbbVie" and "passwordreset.com").
 */
export function findProtectedTerms(text) {
  const candidates = [];
  for (const pattern of [...FIXED_TERM_PATTERNS, WEB_ADDRESS]) {
    for (const match of String(text ?? "").matchAll(pattern)) {
      candidates.push({ start: match.index, end: match.index + match[0].length, text: match[0] });
    }
  }
  candidates.sort((a, b) => b.end - b.start - (a.end - a.start) || a.start - b.start);
  const chosen = [];
  for (const candidate of candidates) {
    if (chosen.every((other) => candidate.end <= other.start || candidate.start >= other.end)) chosen.push(candidate);
  }
  return chosen.sort((a, b) => a.start - b.start);
}

const escapeHtml = (text) => text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

/**
 * The text for TranslateText with each term marked do-not-translate. TranslateText has no content-type
 * parameter; AWS's own example passes the HTML in the plain Text field. The rest of the text is
 * HTML-escaped, so a "<" or "&" the speaker said is not read as markup.
 * @param {string} text
 * @param {{start: number, end: number}[]} terms  from findProtectedTerms(text)
 */
export function wrapForTranslate(text, terms) {
  let out = "";
  let at = 0;
  for (const term of terms) {
    out += escapeHtml(text.slice(at, term.start));
    out += `<span translate="no">${escapeHtml(text.slice(term.start, term.end))}</span>`;
    at = term.end;
  }
  return out + escapeHtml(text.slice(at));
}

// Translate may give the attribute back with or without quotes.
const SPAN_OPEN = /<span[^>]*translate\s*=\s*["']?no["']?[^>]*>/gi;
const SPAN_CLOSE = /<\/span\s*>/gi;
const ENTITIES = { amp: "&", lt: "<", gt: ">", quot: '"', "#39": "'", apos: "'" };

/** Translate's output for wrapForTranslate's input, back to plain text: marks removed, entities decoded. */
export function unwrapTranslated(text) {
  return String(text ?? "")
    .replace(SPAN_OPEN, "")
    .replace(SPAN_CLOSE, "")
    // One pass, so "&amp;lt;" becomes "&lt;" and not "<".
    .replace(/&(amp|lt|gt|quot|#39|apos);/g, (_, name) => ENTITIES[name]);
}

/** How many of the terms are not in the translated text, exactly as written. */
export function countMissingTerms(terms, translatedText) {
  return terms.filter((term) => !String(translatedText ?? "").includes(term.text)).length;
}
