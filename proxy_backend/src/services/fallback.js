// Copyright 2025 Amazon.com, Inc. or its affiliates. All Rights Reserved.
// SPDX-License-Identifier: MIT-0
import { TranslateTextCommand } from "@aws-sdk/client-translate";
import { SynthesizeSpeechCommand } from "@aws-sdk/client-polly";
import { errorFields } from "../logger.js";
import { correctMisWrites, countMissingTerms, findProtectedTerms, unwrapTranslated, wrapForTranslate } from "./protectedTerms.js";
import { toSpeechInput } from "./speechText.js";

/**
 * The Translate + Polly fallback, run server-side. Mirrors the webapp's previous behaviour:
 *  - Translate fails or returns nothing -> 502, the webapp then leaves Nova Sonic's output alone.
 *  - Polly fails -> 200 with audio: null, so the translated text still reaches the transcript.
 *  - Source and target the same -> the text is already in the target language (Nova Sonic's own
 *    hearing of the agent, fix 4) and is only spoken; Translate is not called.
 *
 * fix 16: known mis-writes of protected terms (AbbVie, web addresses) are corrected first, and the terms
 * are marked do-not-translate, so the returned translatedText shows them exactly as written.
 * fix 15/16: Polly gets SSML when the text has an ID number or a protected term (speechText.js). If Polly
 * rejects the SSML, the plain translated text is spoken instead, as before, so the listener never loses
 * the audio because of the reading hints.
 */
export async function runFallback({ text, sourceLanguageCode, targetLanguageCode, voice }, { translate, polly, logger, logContext }) {
  const source = correctMisWrites(text);
  let translatedText;
  if (sourceLanguageCode.toLowerCase() === targetLanguageCode.toLowerCase()) {
    translatedText = source;
  } else {
    const terms = findProtectedTerms(source);
    try {
      const result = await translate.send(
        new TranslateTextCommand({
          Text: terms.length ? wrapForTranslate(source, terms) : source,
          SourceLanguageCode: sourceLanguageCode,
          TargetLanguageCode: targetLanguageCode,
        }),
      );
      translatedText = result?.TranslatedText || "";
      if (terms.length) {
        translatedText = unwrapTranslated(translatedText);
        const missing = countMissingTerms(terms, translatedText);
        if (missing) logger.warn("translate changed protected terms", { ...logContext, terms: terms.length, missing });
      }
      translatedText = translatedText.trim();
    } catch (err) {
      logger.warn("translate failed", { ...logContext, ...errorFields(err) });
      return { status: 502, body: { error: "translateFailed" } };
    }
  }
  if (!translatedText) return { status: 502, body: { error: "translateEmpty" } };

  let audio = null;
  let audioError = false;
  if (voice) {
    const synthesize = async (input, textType) => {
      const speech = await polly.send(
        new SynthesizeSpeechCommand({
          Text: input,
          // Plain text is sent as before, without a TextType (Polly's default is text).
          ...(textType === "ssml" ? { TextType: "ssml" } : {}),
          OutputFormat: "mp3",
          VoiceId: voice.voiceId,
          Engine: voice.engine,
        }),
      );
      return Buffer.from(await speech.AudioStream.transformToByteArray()).toString("base64");
    };
    const speech = toSpeechInput(translatedText, { engine: voice.engine, targetLanguageCode });
    try {
      try {
        audio = await synthesize(speech.text, speech.textType);
      } catch (err) {
        if (speech.textType !== "ssml") throw err;
        // The error message is left out: it can quote the SSML, which holds call text.
        logger.warn("polly ssml failed, retried as plain text", { ...logContext, voiceId: voice.voiceId, engine: voice.engine, errorName: err?.name });
        audio = await synthesize(translatedText, "text");
      }
    } catch (err) {
      audioError = true;
      logger.warn("polly failed", { ...logContext, voiceId: voice.voiceId, engine: voice.engine, ...errorFields(err) });
    }
  }
  return { status: 200, body: { translatedText, audio, audioError } };
}
