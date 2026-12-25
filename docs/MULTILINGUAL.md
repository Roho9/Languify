# From understanding to answering in seven languages

Research and engineering notes · 19 December 2026

Languify is for people who understand a familiar language more readily than they can answer in it. Someone may follow a whole conversation and still need help finding the first word of a reply. They may know what a phrase sounds like and have little experience reading it. The interface and explanations are in English. Learners choose a practice language and can change it at any time.

The [Conversations pilot](CONVERSATIONS.md) adds booking and train tasks for both roles in all seven courses. Treat the authored examples as candidate phrases. Have fluent speakers check register, regional meaning, pronunciation guides and natural replies independently. Validate device recognition separately. Unsupported or mixed utterances can receive no suggestion without lowering a learner’s profile.

## Why these five additions

We counted total speakers worldwide, including people who learned the language later, then excluded English. The [2026 comparison of Ethnologue and Unicode CLDR](https://accessmultilingual.com/resources/most-spoken-languages-in-the-world) reproduces the individual-language ranking and explains why estimates differ. Mandarin Chinese, Hindi and Spanish place second through fourth worldwide. Standard Arabic and French place fifth and sixth. Their order changed between editions, but both are in the same group. This metric describes reach. It cannot tell us how many receptive bilinguals would want each course.

| Practice language | Total speakers, rounded for the five additions | Code and requested speech locale | Reading and scope |
|---|---:|---|---|
| Mandarin Chinese | 1.18 billion | zh · zh-CN | Simplified characters and Hanyu Pinyin with tone marks. Cantonese is a separate language. |
| Hindi | 611 million | hi · hi-IN | Devanagari and a spoken Latin reading. Check the speaker’s gender and relationship before committing to an ending. |
| Spanish | 561 million | es · es-MX | Everyday Latin American Spanish with a Mexican speech preference. Keep accents, ñ and opening punctuation. |
| Modern Standard Arabic | 335 million | ar · ar-SA | Arabic and a Latin reading. Standard examples can differ considerably from speech at home. |
| French | 334 million | fr · fr-FR | Everyday French with a France speech preference. Keep accents, ligatures and apostrophes. |
| Tamil | Existing course | ta · ta-IN | Tamil script, familiar spoken examples and Latin readings. |
| Malayalam | Existing course | ml · ml-IN | Malayalam script, everyday examples and Latin readings. |

The app uses short codes for saved data and service requests. Locale identifiers are preferences submitted to iOS. A speech locale cannot determine a person’s origin or family dialect. Spanish and French use one visible spelling. Switching the display to English first still allows practice in the other direction.

## What the research changes in the app

1. **Separate the skills.** [Research on receptive bilingual profiles](https://benjamins.com/catalog/lab.17080.she) describes different paths to understanding a language without regularly producing it. [Research on heritage receptive bilinguals in Labrador Inuttitut](https://www.cambridge.org/core/journals/bilingualism-language-and-cognition/article/abs/grammar-without-speech-production-the-case-of-labrador-inuttitut-heritage-receptive-bilinguals/02BFAB3E09E281BA13C757F6C5F882C2) examines the comprehension and production gap in a specific community. Languify asks separately about understanding, speaking and reading for each language. A fluent listener can begin with an everyday exchange even if they need a reading guide.
2. **Start with a meaningful turn.** The [ACTFL novice Can-Do statements](https://www.actfl.org/uploads/files/general/Resources-Publications/Can-Do-Novice.pdf) separate interpreting a message from engaging in an exchange. Family replies offers a relative’s question, the option to listen first, one useful expression in context and one possible response. The learner can try a different wording. Matching the tiles demonstrates a single example.
3. **Practise retrieval in both directions.** In [a small controlled vocabulary study](https://www.jstage.jst.go.jp/article/katejournal/30/0/30_11/_article/-char/en), practising production helped participants retrieve forms on a productive test. The study used invented English words with 18 university students. We use this as a design rationale. Learners hide the reply, try to say it and mark whether they needed a hint. Learn offers a retry. These unrecorded checks stay separate from measured assessments. No clinical, fluency or retention benefit has been demonstrated for Languify.
4. **Keep real differences visible.** [Pinyin orthography](https://www.pinyin.info/readings/zyg/rules.html) informs tone marks and spacing. [Michigan State’s Basic Hindi](https://openbooks.lib.msu.edu/basichindi/) covers agreement and pronouns. The [RAE and ASALE discussion of voseo](https://www.rae.es/dpd/voseo) and [UT Austin’s French pronoun guide](https://www.laits.utexas.edu/tex/pr/pro2.html) illustrate why forms of address need context. A household can use a different form than the course. Ask reviewers to identify natural alternatives.
5. **Name the variety.** [Research on lexical and sound differences between spoken Palestinian Arabic and MSA](https://pmc.ncbi.nlm.nih.gov/articles/PMC5702653/) illustrates the consequences of combining varieties under a single label. The study concerns children in a particular community. It does not measure adult learners or this app. Languify explicitly names Modern Standard Arabic and keeps the Arabic phrase separate from its left-to-right reading, following [W3C Arabic layout guidance](https://www.w3.org/TR/alreq/).

## A five-minute practice session

On **Home**, use the globe to select Spanish. Open **Learn → Family replies**. Try *¿Qué quieres tomar?* Say a response before looking up *quieres*. Build *Quiero agua, gracias.* Hide it and answer again without reading. Save the expression, then mark whether you needed a hint. Switch to another language and return. The quiz and review queue should follow the current language. Your earlier checks, goals, reading preference and skill evidence should return when you switch back.

Every language includes six offline exchanges and 21 starter entries. Six of those entries reconnect to the exchanges. Across seven languages that gives 42 conversations and 147 entries, with deliberate overlap. Practice works without an AI account, network, microphone or installed recognizer. Listening to examples requires a matching system voice.

## Live Rewind

- The app requests the primary model plus an optional English cross-check. Hindi, Malayalam and Tamil use Indian English. The others use US English. iOS checks [equivalent recognition locales](https://developer.apple.com/documentation/speech/speechtranscriber/supportedlocale(equivalentto:)) and [reservation capacity](https://developer.apple.com/documentation/speech/assetinventory/maximumreservedlocales). The learner can release unused reservations manually. No device is assumed to hold all models at once. Recognition and synthesis availability are independent.
- Start only after everyone agrees. Switching languages ends the session, cancels old work and clears buffered conversation. Progress is per language. Consent for the disclosed processor, response mode and usage limits apply across languages. A permitted request can include text, current ratings and recent words for the selected language. The app keeps microphone audio on the iPhone.
- In **How to reply**, a validated answer can play the English explanation followed by one phrase in the selected voice. It checks the route again at the transition. An unavailable voice, uncertain answer, low recognition confidence or slash-separated alternative can prevent the second stage. Siri controls its own route. Check Bluetooth disconnects on physical hardware.
- The server uses [pinyin-pro](https://github.com/zh-lx/pinyin-pro) locally to match Mandarin readings. Script checks use Unicode letter properties. [Unicode’s script specification](https://www.unicode.org/reports/tr24/) helps explain why script membership alone cannot identify a language. English, French and Spanish share letters, homophones need context and a valid response can still mistranslate a phrase.

## Evidence and limits

On 19 December the first Gemma 3 27B run with seven invented tea offers produced six answers and an empty Arabic answer that validation rejected. A follow-up with prompt version 2026-12-19.2 returned a suggested reply in each language. The seven calls took roughly 11 to 15 seconds each on the development Mac. This was one invented text request per language. It excluded speech recognition, iPhone networking and playback.

The Mandarin answer omitted its source interpretation. The Malayalam answer gave an inconsistent reading and the Hindi summary mentioned two gender endings while its card used one. Client checks now derive the spoken English reply from the card gloss, reuse an exact offline reading for recognized examples in the Indic courses and skip automatic playback for combined alternatives. The seven follow-up reply cards passed a separate Swift decoding and validation check. A model can still choose the wrong gender, formality or sense. Neither the English gloss nor the native reading has been independently certified.

An isolated lookup check recovered each of the 147 starter forms given its corresponding reading. That tests internal consistency under ideal conditions. Real-world retrieval still needs noisy phrases, competing words, rapid speech and code-switches. Archived Tamil speech measurements cannot be extrapolated to a different language or phone.

## Before release

- Have at least two fluent speakers per language independently check all examples for meaning, register, voice, natural alternatives and reading accuracy. Review Modern Standard Arabic separately from each home dialect under consideration. Follow the [review criteria](benchmarks/TranslationReviewRubric.md).
- Test permission, model download, unsupported models, switching during capture and playback, cancellation, headphone loss and deletion on a real phone. Record the exact locale, iOS build and output route. Run [D1 through D10](TESTING_CHECKLIST.md) separately per language. Use the [benchmark guide](../Benchmarks/README.md) to separate synthetic and human evidence.
- Measure target-word retrieval, meaning accuracy, uncertainty, latency and failure rates per language with permission. The project’s [evaluation plan](AI_PROVIDERS.md) sets separate targets of 80% target hits and 90% correct meanings among answered items. Report abstentions and reviewer disagreements. These are acceptance targets.
