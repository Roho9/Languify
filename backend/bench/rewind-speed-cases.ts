import { ExplainRequest, Language } from "../src/schemas.js";

// Entirely invented. The texts never come from the microphone, journal or user.
export const groups = ["dinner", "tea", "sentence", "word", "ambiguous", "absent", "mixed"] as const;
export type Group = typeof groups[number];
type Material = {
  dinner: [question: string, hint: string, target: string];
  tea: string;
  sentence: string;
  key: [question: string, hint: string, target: string];
  alternatives: [string, string];
};
const material: Record<Language, Material> = {
  ta: {
    dinner: ["உனக்கு என்ன வேணும்?", "venum", "வேணும்"], tea: "டீ வேணுமா?",
    sentence: "ரயில் ஆறு மணிக்குப் புறப்படுகிறது.",
    key: ["சாவி எங்கே?", "saavi", "சாவி"], alternatives: ["பால்", "பாலம்"],
  },
  ml: {
    dinner: ["നിനക്ക് എന്ത് വേണം?", "venam", "വേണം"], tea: "ചായ വേണോ?",
    sentence: "ട്രെയിൻ ആറു മണിക്ക് പുറപ്പെടും.",
    key: ["താക്കോൽ എവിടെ?", "thaakkol", "താക്കോൽ"], alternatives: ["പാൽ", "പാലം"],
  },
  zh: {
    dinner: ["你想喝什么？", "xiǎng", "想"], tea: "你想喝茶吗？",
    sentence: "火车六点出发。", key: ["钥匙在哪里？", "yàoshi", "钥匙"], alternatives: ["买", "卖"],
  },
  hi: {
    dinner: ["तुम्हें क्या चाहिए?", "chaahiye", "चाहिए"], tea: "क्या आप चाय लेंगे?",
    sentence: "ट्रेन छह बजे चलेगी।", key: ["चाबी कहाँ है?", "chaabi", "चाबी"], alternatives: ["कला", "काला"],
  },
  es: {
    dinner: ["¿Qué quieres tomar?", "quieres", "quieres"], tea: "¿Quieres té?",
    sentence: "El tren sale a las seis.", key: ["¿Dónde está la llave?", "llave", "llave"], alternatives: ["casa", "caza"],
  },
  ar: {
    dinner: ["ماذا نشرب؟", "nashrab", "نشرب"], tea: "هل تريد الشاي؟",
    sentence: "ينطلق القطار في الساعة السادسة.", key: ["أين المفتاح؟", "al-miftah", "المفتاح"], alternatives: ["قلب", "كلب"],
  },
  fr: {
    dinner: ["Tu veux boire quoi ?", "veux", "veux"], tea: "Tu veux du thé ?",
    sentence: "Le train part à six heures.", key: ["Où est la clé ?", "clé", "clé"], alternatives: ["verre", "vert"],
  },
};


// Optional stress set. Early travel plans and a different person's affirmative
// distract from the final negative. Include a code-switched turn, imperfect
// secondary recognition and competing transcription alternatives.
const mixed: Record<Language, [string, string, string, string]> = {
  ta: ["naalaikku morning station pogalaam", "naan en ticket vaangitten", "avanga ticket vaangala", "avanga ticket vaanginaanga"],
  ml: ["naale morning stationil pokaam", "njaan ente ticket vaangi", "avar ticket vaangiyilla", "avar ticket vaangi"],
  hi: ["kal morning station chalte hain", "maine apna ticket kharida", "unhone ticket nahin kharida", "unhone ticket kharida"],
  zh: ["明天早上去 station 吧。", "我买了自己的票。", "他们没买票。", "他们买票了。"],
  es: ["Mañana vamos a la estación por la mañana.", "Yo compré mi boleto.", "Ellos no compraron el boleto.", "Ellos compraron el boleto."],
  ar: ["سنذهب إلى المحطة في الصباح.", "اشتريت تذكرتي.", "لم يشتروا التذكرة.", "اشتروا التذكرة."],
  fr: ["On va à la gare demain matin.", "J’ai acheté mon billet.", "Ils n’ont pas acheté le billet.", "Ils ont acheté le billet."],
};
function longerWindow(language: Language) {
  const [plan, mine, last, alternate] = mixed[language];
  return {
    language_code: language, window_seconds: 120,
    primary: [
      { start: 5, end: 8, text: plan, confidence: 0.88 },
      { start: 39, end: 42, text: "Okay, see you by the ticket office.", confidence: 0.76 },
      { start: 94, end: 96, text: mine, confidence: 0.94 },
      { start: 115, end: 119, text: last, confidence: 0.96, alternatives: [alternate] },
    ],
    english: [
      { start: 39, end: 42, text: "Okay, see you by the ticket office.", confidence: 0.97 },
      { start: 115, end: 119, text: "ticket", confidence: 0.18, alternatives: ["tick it"] },
    ],
  };
}

export function fixture(language: Language, scenario: Group) {
  const m = material[language];
  const word = scenario === "dinner" ? m.dinner : scenario === "word" ? m.key : undefined;
  const ambiguous = scenario === "ambiguous";
  const texts = ambiguous ? m.alternatives : [word?.[0] ?? (scenario === "tea" ? m.tea :
    scenario === "sentence" ? m.sentence : "We locked the door before leaving.")];
  const kind = word || ambiguous ? "word" : scenario === "tea" ? "respond" : "sentence";
  const request = ExplainRequest.parse({
    language, kind, question: scenario === "mixed" ? "What did that last sentence mean?" :
      kind === "word" ? "What does that word mean?" :
      kind === "respond" ? "How can I say yes?" : "What did that sentence mean?",
    sounds_like: ambiguous ? m.alternatives.join(" or ") : word?.[1],
    learner: { comprehension: 4, speaking: 2, reading: 1 },
    transcript: scenario === "mixed" ? longerWindow(language) : { language_code: language, window_seconds: 30,
      primary: texts.map((text, i) => ({ text, start: i * 4, end: i * 4 + (scenario === "tea" ? 3 : 4) })), english: [] },
  });
  return { id: language + "-" + scenario, language, scenario, request,
    target: word?.[2], options: ambiguous ? m.alternatives : undefined };
}

export type SpeedCase = ReturnType<typeof fixture>;
export const speedCases = groups.flatMap(group => Language.options.map(language => fixture(language, group)));
