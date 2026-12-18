// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
import { test } from "node:test";
import assert from "node:assert/strict";
import { DIGITS_MIN_LENGTH, spokenTerm, toArabicDigits, toSpeechInput } from "../src/services/speechText.js";

const neuralEs = { engine: "neural", targetLanguageCode: "es" };
const digits = (group) => `<say-as interpret-as="digits">${group}</say-as>`;

test("speech: text with no ID number and no protected term is sent as plain text, unchanged", () => {
  const text = `Your total is $1,500 & the "fee" is 3.50, it's due 09/06/1988 at 8:30 for 3 people in 2024.`;
  assert.deepEqual(toSpeechInput(text, neuralEs), { text, textType: "text" });
});

test("speech: fix 15: a run of 5 or more digits is read digit by digit", () => {
  assert.equal(DIGITS_MIN_LENGTH, 5);
  assert.deepEqual(toSpeechInput("My ID is 456789.", neuralEs), {
    text: `<speak>My ID is ${digits("456789")}.</speak>`,
    textType: "ssml",
  });
  assert.equal(toSpeechInput("Code 12345", neuralEs).text, `<speak>Code ${digits("12345")}</speak>`);
  assert.equal(toSpeechInput("Code 1234", neuralEs).textType, "text");
});

test("speech: fix 15: digit groups split by a space or hyphen count together and keep a space between them", () => {
  assert.equal(toSpeechInput("ID 456 789", neuralEs).text, `<speak>ID ${digits("456")} ${digits("789")}</speak>`);
  assert.equal(toSpeechInput("Call 555-123-4567 now", neuralEs).text, `<speak>Call ${digits("555")} ${digits("123")} ${digits("4567")} now</speak>`);
  assert.equal(toSpeechInput("ID 4 5 6 7 8 9", neuralEs).text, `<speak>ID ${["4", "5", "6", "7", "8", "9"].map(digits).join(" ")}</speak>`);
});

test("speech: fix 15: amounts, decimals, times and dates are not read digit by digit", () => {
  for (const text of ["$1,500", "3.50", "8:30", "09/06/1988", "$12,345.67", "123456.78", "1,234,567"]) {
    assert.equal(toSpeechInput(`It is ${text} today`, neuralEs).textType, "text", text);
  }
  // An ID next to an amount: only the ID is wrapped.
  assert.equal(toSpeechInput("ID 456789 owes $1,500", neuralEs).text, `<speak>ID ${digits("456789")} owes $1,500</speak>`);
});

test("speech: SSML escapes the text around the hints", () => {
  assert.equal(
    toSpeechInput(`A & B <x> "q" it's 45678`, neuralEs).text,
    `<speak>A &amp; B &lt;x&gt; &quot;q&quot; it&apos;s ${digits("45678")}</speak>`,
  );
});

test("speech: fix 15: Devanagari digits are read as 0-9 (English words for the Hindi voice)", () => {
  assert.equal(toArabicDigits("०१२३४५६७८९"), "0123456789");
  const hindi = { engine: "neural", targetLanguageCode: "hi" };
  assert.deepEqual(toSpeechInput("आईडी ४५६७८९ है", hindi), { text: `<speak>आईडी ${digits("456789")} है</speak>`, textType: "ssml" });
  // Short numbers stay plain text, with the digits changed.
  assert.deepEqual(toSpeechInput("३ बजे", hindi), { text: "3 बजे", textType: "text" });
});

test("speech: fix 16: protected terms are spoken in their clear form", () => {
  assert.equal(spokenTerm("AbbVie.passwordreset.com"), "Ab Vee dot password reset dot com");
  assert.equal(spokenTerm("passwordreset.com"), "password reset dot com");
  assert.equal(spokenTerm("AbbVie"), "Ab Vee");
  assert.equal(spokenTerm("Example.COM"), "example dot com");
  assert.equal(spokenTerm("help.my-site.org"), "help dot my-site dot org");
  const english = { engine: "generative", targetLanguageCode: "en" };
  assert.deepEqual(toSpeechInput("Please go to AbbVie.passwordreset.com.", english), {
    text: "<speak>Please go to Ab Vee dot password reset dot com.</speak>",
    textType: "ssml",
  });
});

test("speech: fix 16: <lang> only for a neural voice whose language is not English or Hindi, never for generative", () => {
  const text = "Vaya a AbbVie.passwordreset.com";
  assert.equal(toSpeechInput(text, neuralEs).text, '<speak>Vaya a <lang xml:lang="en-US">Ab Vee dot password reset dot com</lang></speak>');
  assert.equal(toSpeechInput(text, { engine: "neural", targetLanguageCode: "pt-PT" }).text.includes("<lang"), true);
  for (const voice of [
    { engine: "generative", targetLanguageCode: "es" },
    { engine: "neural", targetLanguageCode: "en" },
    { engine: "neural", targetLanguageCode: "hi" },
    { engine: "standard", targetLanguageCode: "ar" },
  ]) {
    assert.equal(toSpeechInput(text, voice).text, "<speak>Vaya a Ab Vee dot password reset dot com</speak>", JSON.stringify(voice));
  }
});

test("speech: a protected term and an ID number in one sentence", () => {
  assert.equal(
    toSpeechInput("AbbVie ID 456789", { engine: "generative", targetLanguageCode: "es" }).text,
    `<speak>Ab Vee ID ${digits("456789")}</speak>`,
  );
});
