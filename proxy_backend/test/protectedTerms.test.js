// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  correctMisWrites,
  countMissingTerms,
  findProtectedTerms,
  unwrapTranslated,
  wrapForTranslate,
} from "../src/services/protectedTerms.js";

const found = (text) => findProtectedTerms(text).map((term) => term.text);

test("terms: the whole address is corrected from how Transcribe writes it", () => {
  for (const heard of [
    "abbvie.passwordreset.com",
    "AbbVie dot password reset dot com",
    "Ab vee dot password-reset dot com",
    "abvee.password reset.com",
    "ABVY dot PASSWORDRESET dot COM",
    "AbbVie. passwordreset.com",
  ]) {
    assert.equal(correctMisWrites(`Go to ${heard} now`), "Go to AbbVie.passwordreset.com now", heard);
  }
});

test("terms: passwordreset.com and AbbVie are corrected on their own", () => {
  assert.equal(correctMisWrites("visit password reset dot com"), "visit passwordreset.com");
  assert.equal(correctMisWrites("visit password-reset.com"), "visit passwordreset.com");
  assert.equal(correctMisWrites("I work at abbvie and Abb Vie"), "I work at AbbVie and AbbVie");
});

test("terms: AV before help desk, helpline or service desk is AbbVie", () => {
  for (const [heard, corrected] of [
    ["Welcome to AV helpdesk.", "Welcome to AbbVie helpdesk."],
    ["Welcome to AV help desk", "Welcome to AbbVie help desk"],
    ["Welcome to A.V. help desk", "Welcome to AbbVie help desk"],
    ["Welcome to A V help-desk", "Welcome to AbbVie help-desk"],
    ["welcome to av Helpdesk", "welcome to AbbVie Helpdesk"],
    ["the AV service desk", "the AbbVie service desk"],
    ["call the AV helpline", "call the AbbVie helpline"],
  ]) {
    assert.equal(correctMisWrites(heard), corrected, heard);
  }
  for (const other of ["The AV equipment is broken", "Check the AV cable", "Turn left on Ave help desk", "Welcome to the help desk"]) {
    assert.equal(correctMisWrites(other), other, other);
  }
});

test("terms: correcting twice gives the same text", () => {
  for (const text of ["Welcome to AV helpdesk", "Go to abbvie dot password reset dot com", "AbbVie. passwordreset.com"]) {
    assert.equal(correctMisWrites(correctMisWrites(text)), correctMisWrites(text), text);
  }
});

test("terms: Abby is a name and is left alone", () => {
  assert.equal(correctMisWrites("Abby called about her password"), "Abby called about her password");
  assert.deepEqual(found("Abby called"), []);
});

test("terms: the longest match wins, and other web addresses are protected too", () => {
  assert.deepEqual(found("Go to AbbVie.passwordreset.com"), ["AbbVie.passwordreset.com"]);
  assert.deepEqual(found("AbbVie uses passwordreset.com"), ["AbbVie", "passwordreset.com"]);
  assert.deepEqual(found("See help.example.org or EXAMPLE.COM"), ["help.example.org", "EXAMPLE.COM"]);
  assert.deepEqual(found("It costs 3.50 at 8:30, Mr. Smith"), []);
  const [term] = findProtectedTerms("At AbbVie today");
  assert.deepEqual(term, { start: 3, end: 9, text: "AbbVie" });
});

test("terms: wrapped for Translate with the rest escaped, then unwrapped", () => {
  const text = "Tom & Ann <say> go to AbbVie.passwordreset.com";
  const wrapped = wrapForTranslate(text, findProtectedTerms(text));
  assert.equal(wrapped, 'Tom &amp; Ann &lt;say&gt; go to <span translate="no">AbbVie.passwordreset.com</span>');
  assert.equal(unwrapTranslated(wrapped), text);
});

test("terms: unwrapping accepts the attribute quoted or not, and decodes the entities once", () => {
  assert.equal(unwrapTranslated("Vaya a <span translate=no>AbbVie</span> ahora"), "Vaya a AbbVie ahora");
  assert.equal(unwrapTranslated("<span translate='no'>AbbVie</span>"), "AbbVie");
  assert.equal(unwrapTranslated('<SPAN class="x" translate = "no">AbbVie</SPAN >'), "AbbVie");
  assert.equal(unwrapTranslated("&amp; &lt; &gt; &quot; &#39; &apos; &amp;lt;"), `& < > " ' ' &lt;`);
});

test("terms: a term Translate changed is counted as missing", () => {
  const terms = findProtectedTerms("AbbVie and passwordreset.com");
  assert.equal(countMissingTerms(terms, "AbbVie y passwordreset.com"), 0);
  assert.equal(countMissingTerms(terms, "Abbvie y password reset.com"), 2);
});
