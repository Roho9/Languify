import { describe, expect, it } from "vitest";
import { fixture } from "../bench/rewind-speed-cases.js";
import { compactSchema, expandAnswer } from "../src/ai/compact.js";
import type { Language } from "../src/schemas.js";

// An undefined answer sends this request to the existing full validator.
// Exercise the compact check in isolation, without starting a model.
function check(language: Language, text: string, native_script: string, reading?: string) {
  const request = fixture(language, "sentence").request;
  request.transcript.primary[0].text = text;
  const answer = { sentenceNative: native_script, translation: "Synthetic gloss." };
  return expandAnswer(request, compactSchema(request)!.parse({ answer: { ...answer, reading } }));
}

describe("compact source verification", () => {
  it.each([
    ["hi", "Unhone ticket nahin kharida.", "उन्होंने टिकट नहीं खरीदा।", "उन्होंने टिकट खरीदा।"],
    ["ml", "Avar ticket vaangiyilla.", "അവർ ടിക്കറ്റ് വാങ്ങിയില്ല.", "അവർ ടിക്കറ്റ് വാങ്ങി."],
    ["ta", "Avanga ticket vaangala.", "அவங்க டிக்கெட் வாங்கல.", "அவங்க டிக்கெட் வாங்கினாங்க."],
    ["ar", "Lam yashtarū at-tadhkira.", "لَمْ يَشْتَرُوا التذكرة.", "اشتروا التذكرة."],
    ["zh", "Tāmen méi mǎi piào.", "他们没买票。", "他们买票了。"],
  ] as const)("checks %s negation in the native quote even when the reading matches", (language, text, negative, affirmative) => {
    expect(check(language, text, negative, text)?.status).toBe("answered");
    expect(check(language, text, affirmative, text)).toBeUndefined();
  });

  it("rejects inserted negation and preserves natural variation in the reading", () => {
    const text = "Unhone ticket kharida.";
    expect(check("hi", text, "उन्होंने टिकट खरीदा।", "Unhone ticket kharīda")?.status).toBe("answered");
    expect(check("hi", text, "उन्होंने टिकट नहीं खरीदा।", text)).toBeUndefined();
  });

  it("keeps ordinary Tamil endings and tone-marked Mandarin words on the compact path", () => {
    expect(check("ta", "Nalla naal.", "நல்ல நாள்.", "Nalla naal.")?.status).toBe("answered");
    expect(check("zh", "Měi tiān.", "每天。", "Měi tiān.")?.status).toBe("answered");
  });

  it.each([
    ["hi", "Train 6:30 baje chalegi.", "ट्रेन ६:३० बजे चलेगी।", "ट्रेन ७:३० बजे चलेगी।"],
    ["ml", "6 roopa.", "൬ രൂപ.", "൭ രൂപ."],
    ["ta", "6 roobaa.", "௬ ரூபா.", "௭ ரூபா."],
    ["ar", "6.30 dinar.", "٦٫٣٠ دينار.", "٦٣٠ دينار."],
    ["zh", "6 diǎn.", "６点。", "７点。"],
  ] as const)("checks numbers in the %s quote as well as the reading", (language, text, same, changed) => {
    expect(check(language, text, same, text)?.status).toBe("answered");
    expect(check(language, text, changed, text)).toBeUndefined();
    expect(check(language, text, same, text.replace("6", "7"))).toBeUndefined();
  });

  it.each([
    ["fr", "Il l’a fait ?", "Il l'a fait?", "Il la fait ?"],
    ["es", "¿A las 6.30?", "A las 6.30", "¿A las 630?"],
    ["es", "A parte de la clase.", "a  parte de la clase", "Aparte de la clase."],
    ["es", "Hoy, no mañana.", "Hoy, no mañana", "Hoy no, mañana."],
  ] as const)("accepts %s typography without erasing meaning in %s", (language, text, same, changed) => {
    expect(check(language, text, same)?.status).toBe("answered");
    expect(check(language, text, changed)).toBeUndefined();
  });

  it("does not let a romanized reading change a separator between digit groups", () => {
    expect(check("hi", "Train 6:30 baje chalegi.", "ट्रेन ६:३० बजे चलेगी।", "Train 6-30 baje chalegi.")).toBeUndefined();
  });

  it("rejects conflicting digits in a reading without requiring digits for spelled-out numbers", () => {
    const train = "ट्रेन ६ बजे चलेगी।";
    expect(check("hi", train, train, "Train 6 baje chalegi.")?.status).toBe("answered");
    expect(check("hi", train, train, "Train chhah baje chalegi.")?.status).toBe("answered");
    expect(check("hi", train, train, "Train 7 baje chalegi.")).toBeUndefined();
  });
});
