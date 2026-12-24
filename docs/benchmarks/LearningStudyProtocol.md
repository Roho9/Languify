# Learning-impact study protocol (not yet run)

No learning outcome has been measured. Any claim about retention or speaking improvement requires this study (or a stronger one) with real, consented participants.

## Questions

1. Does Languify's FSRS scheduling improve recall of words learners actually encountered, compared with a fixed schedule?
2. Do learners produce more complete, correct heritage-language sentences after four weeks of use?

## Design

- Participants: receptive bilinguals of each [target language](../MULTILINGUAL.md), analyzed separately by language and prior speaking ability, 18+, informed consent, ethics review if run through a university. Target at least 30 per arm for retention (power for a 10 percentage-point difference is limited at this size; report it as a pilot).
- Within-subject retention comparison: each participant's saved words are randomly split into FSRS and fixed-interval (1, 3, 7, 14 days) arms. Same number of reviews offered per arm.
- Recall tests: immediate, 24 h, 7 days, 30 days. Prompt: hear the English meaning, say the word. Scored by two blind raters.
- Speaking: the same 6 prompts (talking to parents, describing your day, ...) at baseline and week 4, recorded with consent, scored with the rubric below by two blind raters who do not know which recording is which week.

## Speaking rubric (0 to 3 each)

Vocabulary used, sentence completion, grammatical accuracy, pronunciation intelligibility, fluency (pauses, English fallback).

## Analysis

- Retention: mixed-effects logistic regression (recall ~ arm × interval + (1 | participant) + (1 | word)); report percentage-point differences with 95% CIs.
- Speaking: paired differences with bootstrap CIs; inter-rater agreement (weighted kappa).
- Without a comparison group for speaking, report observed change only and make no causal claim.
- Separate satisfaction surveys from measured learning.

## Data handling

Recordings stored encrypted, deleted after scoring, never used for model training.

## Conversations study · delayed independent transfer

**Proposed protocol v1. No recruitment, data collection or scoring has begun.** This is a separate experiment. The recording plan above does not apply to Conversations. Obtain founder approval, safety staffing, qualified privacy and ethics review, informed consent from all listeners and speakers, and an approved withdrawal and deletion procedure before enrollment. Freeze the analysis, prompts, exclusions, stopping rules, rubric, build and model versions in a preregistration. These proposed thresholds are product decisions, with no measured results yet.

**Question.** After a partner changes a plan unexpectedly, can the learner negotiate another plan without help in a new situation several days later?

[Sato and Lyster](https://www.cambridge.org/core/journals/studies-in-second-language-acquisition/article/abs/peer-interaction-and-corrective-feedback-for-accuracy-and-fluency-development/5008F0E7AFDE31E356CF54211F2ECBDB) observed fluency gains with peer interaction and broader gains when students learned to give feedback. [Kakitani and Kormos](https://www.cambridge.org/core/journals/studies-in-second-language-acquisition/article/effects-of-distributed-practice-on-second-language-fluency-development/4F6787916C198376CAD222934D3B37E4) found similar delayed fluency gains after daily and weekly practice. Both studied English learners. The benefit of private automated feedback, retry and our timing remains open.

### Randomized comparison

1. Invite verified adults who understand familiar speech more readily than they answer in one of the seven courses. Include beginners and people needing reading or accessibility support. Enroll one focal learner per pair with an invited, trained conversational partner who follows the same branching instructions across arms. A willing helper receives no grade. Explain the separate research observers, optional history and coaching choices. Enroll only pairs willing to try either condition. Anyone can withdraw.
2. Establish baseline on a third, equivalent task. Conceal 1:1 allocation in random blocks within language and baseline success. Balance partner assignments, task order and time slots across arms. Both arms get five minutes of the same information-gap practice and identical access to help. For example, only the host knows seven is full. The learner must respond to the alternatives. Control gets a neutral close. Intervention gets private post-call coaching and one spoken retry with a changed condition. Measure added time and abstentions. This tests the whole offer, including its extra practice time.
3. On day 5, allowing days 3–7, give a fresh problem to a new, blinded partner. Counterbalance table and train tasks. Change the times, details and constraint, and reserve each test variant from training, suggestions and saved answers. Use a neutral briefing in an accessible format. No sample phrasing, hints, translation or teacher prompts. Allow ordinary requests for repetition and spontaneous repair. Preserve accessibility aids that supply no answer.
4. **Primary endpoint** is one documented success per randomized learner. Within the first exchange after the surprise, including self-initiated clarification, the learner must respond to the actual constraint, propose or accept a feasible alternative and confirm a relevant detail in the target language without supplied wording. Accept short natural answers, valid dialects and ordinary code-switching. Two independently trained fluent raters per language observe with explicit permission, blind to allocation, prior performance and model output. Record each criterion independently before discussion. Use a third blinded observer for tie-breaking or classify unresolved disagreements as unscorable. Track unequal speaking opportunities separately, since [Son’s paired assessment study](https://arts.unimelb.edu.au/__data/assets/pdf_file/0004/2190892/3.Son_Formatted_Proofed.pdf) found partner-dependent talk quantity.
5. Compare documented success rates by assigned arm, including learners offered no useful card or declining retry. Missing, late, unsafe, unscorable and disconnected attempts contribute no documented success. Report reasons and arm-specific retention separately. Never assign a failed ability rating for missing evidence. Show complete-case and opposite best/worst-case missing-outcome bounds. Honor deletion before analysis and disclose excluded counts where permitted.

### Sample size and decision

Start with 20 per arm in one supported course for feasibility only. Require ≥80% observed follow-up in each arm, an absolute retention gap ≤10 percentage points and resolution of all safety incidents before expansion. Pause immediately for unauthorized disclosure, consent failure or serious harm.

For planning, suppose 40% versus 50% succeed among completers with 80% follow-up in both arms. This yields 32% versus 40% documented success. A two-sided normal approximation for independent proportions at 5% significance and 80% power gives 565 randomized learners per arm before clustering. Simulate the final sample using helper reuse, language mix and observed pilot retention before registration. Do not pool a small feasibility run into confirmation.

Estimate the marginal percentage-point difference and 95% interval from a logistic model adjusted for language, baseline, task order and random intercepts for practice and test partners. Report arm counts, unadjusted risks, sensitivity to missing outcomes and task-by-language variation. Advance a benefit claim only if the point estimate reaches +8 points, the lower 95% limit exceeds zero and retention and safety gates pass. Require separately powered, multiplicity-adjusted tests for language-specific claims.

### Validating feedback and speaking bands separately

Keep **Gathering evidence** during this pilot. A task match cannot support a CEFR level. For a future internal validation, train raters on independent anchors from [CEFR spoken performance](https://www.coe.int/en/web/common-european-framework-reference-languages/table-3-cefr-3.3-common-reference-levels-qualitative-aspects-of-spoken-language-use). Rate range of expression, accuracy of intended meaning and form, fluency across turns, interaction including repairs, and coherence of connected ideas. Evaluate [intelligibility](https://www.coe.int/en/web/common-european-framework-reference-languages/phonological-competence) only with approved listening evidence. Accent, speed and recognition confidence are never ability scores. Leave timing unknown without reliable speech activity. Leave interaction unknown without permitted context.

- Hold out learners, partners and entire task families from development. Include unseen varieties, mixed-language speech and accessibility cases. Compare identical checks using a fluent rater’s verified transcription and the device hypothesis locally, reporting recognition-induced changes. [Koenecke et al.](https://pmc.ncbi.nlm.nih.gov/articles/PMC7149386/) and [Diwan et al.](https://www.isca-archive.org/interspeech_2021/diwan21_interspeech.html) motivate testing disparities and code-switching on our devices. Their error rates cannot predict these results.
- Require at least 12 independent, identifiable turns across three sessions, three tasks and two partners per learner before an internal estimate. Exclude assisted, edited, mixed-source, clipped, dominated or uncertain samples. Keep missing dimensions unknown. Hold the previous estimate on contradictory evidence. Recompute after disputes or deletions and suppress the estimate if coverage falls below minimum. The two current goals cannot satisfy this rule.
- Per language, seek ≥30 independent learners per evaluated band on a separate validation set with tasks capable of eliciting that band. Publish human–human and model–adjudicated confusion matrices across A1–C2 including abstentions. Report linearly weighted kappa on scorable cases with learner-bootstrap 95% intervals. Require human kappa ≥0.75, model kappa ≥0.70 and within 0.10 of human agreement. Require ≥80% coverage of eligible samples, ≤2% false corrections among delivered feedback cards, and zero partner attribution or meaning reversals. Report gaps in coverage and false corrections by variety, device and other approved strata. Investigate gaps over five percentage points. Sparse or inconclusive evidence blocks claims for that group. Recheck on a fresh cohort at each model or rubric change and compare longitudinal changes with human ratings.

### Operational evidence

Count invitations, time from seeking to mutual acceptance, unmatched waits and cancellations, completed exchanges, independent replies per opportunity, learner-rated useful feedback, reviewer-confirmed helpful corrections, retries per offer and safety incidents per 100 calls. Break down access by language, role and broad time zone. Report repeat requests separately from successful repairs.

Report sample size, median, p95 and failed attempts for each timing. Measure final readiness to bidirectional audio, mouth to ear with a common external clock on controlled endpoints, restoration to bidirectional audio after interruption and finish tap to first useful validated card. Separate synthetic fixtures, simulator runs, physical routes and blinded human judgments. A quick abstention is not useful feedback.

Use disclosed live observation in a separately approved study setting. No hidden listeners, stored call audio, persistent transcripts or research telemetry in the pilot. Keep only consented, coded ratings and technical measures in restricted study storage. Set an approved deletion deadline before recruitment. Keep safety reports separate. Suppress small identifiable cells and never put a partner’s words or score in learner exports.
