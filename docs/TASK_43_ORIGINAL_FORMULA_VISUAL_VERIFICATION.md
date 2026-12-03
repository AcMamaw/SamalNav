# Task 43 — Original Formula Visual Verification

**Project:** SAMAL NAV

**Review date:** 28 November 2026

**Scope:** Read-only inspection of the original `manuscript/SAMAL NAV  (1).docx`, including its Office Math equation objects, XML text, and embedded weather action graphic.

**Changes:** This report and its supporting image exhibit were created. No manuscript, source, existing documentation, project configuration, or data was changed. No tests, builds, or database operations were run.

## Summary

The original document supplies strong source-level evidence for all three requested details, but not a conclusive single intended rule:

1. **Equation (4):** the Office Math object is structurally readable. It encodes `F = [1 / (α·D_norm + β·T_norm)] · P_budget · P_time`. This differs materially from Equation (3)'s numerator and subtractive penalties. The expression is recoverable; whether its multiplicative penalty form is intended is an author/adviser question.
2. **Equation (13):** the printed equation literally uses `X_i × X_i`. Table 27 defines `W_i` and `R_i`, and the worked example computes products of `W_i × R_i`, yielding `0.5625`. The document is internally contradictory; intended notation cannot be selected from the evidence.
3. **Weather action at exactly `WRS = 0.75`:** the embedded piecewise rule includes equality in both the adjustment branch (`0.50 ≤ WRS ≤ 0.75`) and reoptimization branch (`WRS ≥ 0.75`). Thus both actions apply literally at 0.75. Table 30 and Table 34 instead place `WRS ≥ 0.75` in the high-risk/reoptimization branch. The conflict needs author/adviser resolution.

## Evidence method and page-location limitation

I inspected the DOCX package's original Office Math Markup Language (OMML) for Equation (4), the literal equation text and nearby variable table/example for Equation (13), and extracted the original embedded weather action image (`word/media/image15.png`). The image exhibit below is an unchanged copy of that embedded graphic.

I attempted a read-only PDF export through Microsoft Word to inspect rendered page images. Word automation could not start in this session and returned: `80070520 A specified logon session does not exist. It may already have been terminated.` Therefore I cannot claim to have visually inspected freshly rendered page images. The page locators below are **cached-pagination estimates** from `w:lastRenderedPageBreak` markers in the DOCX, not independently verified rendered page numbers. The DOCX's stored page-count property is 51, while prior project context describes a 47-page manuscript; these counts do not agree. Confirm the final page numbers in Word before citing them academically.

## 1. MO-GA Equation (4)

**Manuscript locator:** Section `2.3.2.1.3.3`, heading “Equation (4) Fitness Function for Manual Selection and Circuit-Based Planning”; cached-pagination estimate: page 29. The equation is an editable Office Math object, not a raster equation image.

**Exact structure recoverable from the original OMML:**

\[
F = \frac{1}{\alpha * D_{Norm} + \beta * T_{Norm}} * P_{budget} * P_{time}
\]

The fraction has numerator `1`; its denominator contains `α * D_Norm + β * T_Norm`. After the fraction, the equation object contains explicit multiplication tokens between the fraction and `P_budget`, and between `P_budget` and `P_time`. It does **not** contain a CARS-score numerator or subtractive penalty operators. The source uses literal asterisk multiplication tokens.

**Verification and interpretation:** Equation (4) is not unreadable in the original equation object; its earlier extraction loss obscured the fraction layout. It is distinct from Equation (3), which has `Σ RS_i` in the numerator and subtracts the budget and time penalties. The recovered Equation (4) raises a methodological question: if the penalties defined in Eqs. (8) and (9) are zero for within-limit candidates, multiplying by both would make the displayed fitness zero for those cases. This observation does not establish a typo or intended replacement. Adviser/author clarification is required before either formula is revised or implemented as research methodology.

## 2. Weather Risk Score Equation (13)

**Manuscript locator:** Section `2.3.2.1.4.2`, heading “Weather Risk Score (WRS),” under “Equation (13)”; cached-pagination estimate: page 29.

**Literal equation text in the original DOCX:**

> `WRS = Σᵢ₌₁ⁿ (Xᵢ × Xᵢ) / n`

The original equation text contains `X_i × X_i`; it does not display `W_i × R_i` in Equation (13).

**Contradictory nearby evidence:** Table 27 defines `W_i` as the normalized weather severity weight for destination `i` and `R_i` as its route exposure factor. The worked example sets Heavy Rain `W_i = 0.75`, uses three outdoor destinations with `R_1=R_2=R_3=1.00`, and one indoor destination with `R_4=0.00`, then evaluates:

> `WRS = [(0.75×1.00)+(0.75×1.00)+(0.75×1.00)+(0.75×0.00)] / 4 = 0.5625`

That example uses `W_i × R_i`, not `X_i × X_i`. The surrounding prose also describes weather severity and destination exposure as the two inputs. The original manuscript is therefore internally inconsistent. The equation's printed symbols are verified, but the intended formula is **not conclusively recoverable** without author/adviser clarification.

## 3. Weather-risk action at exactly 0.75

**Manuscript locator:** Section `2.3.2.1.4.2.4`, “Weather-Based Decision Rule”; original embedded graphic `word/media/image15.png`; cached-pagination estimate: page 30. The image itself is legible and is included below as an unchanged exhibit.

The graphic literally states:

- `A_Keep`, if `WRS < 0.50`
- `A_Adjust`, if `0.50 ≤ WRS ≤ 0.75`
- `A_Reopt`, if `WRS ≥ 0.75`

At exactly `WRS = 0.75`, **both `A_Adjust` and `A_Reopt` satisfy the displayed conditions**. The graphic does not define which action takes precedence.

Table 30 classifies `WRS ≥ 0.75` as High Weather Risk. Table 34 likewise lists high risk as `WRS ≥ 0.75` and associates it with evaluating affected activities and generating a proposed MO-GA reoptimized itinerary when necessary. This supports the high-risk classification at equality elsewhere in the manuscript, but it does not remove the inclusive overlap in the action graphic. Clarification is required to make the action rule mutually exclusive and deterministic.

![Original embedded weather-risk action rule, extracted without alteration](TASK_43_WRS_ACTION_RULE_VISUAL_EVIDENCE.png)

## Verification result

| Item | Verified result | Evidence | Adviser clarification still required? |
|---|---|---|---|
| MO-GA Equation (4) | Recoverable as `F = [1/(α·D_norm + β·T_norm)]·P_budget·P_time`; numerator is 1, and penalties are multiplied. It is not Equation (3)'s score-over-denominator minus penalties. | Original editable OMML equation object following the Equation (4) heading in Section 2.3.2.1.3.3; cached page estimate 29. | **Yes.** Confirm the intended role of the multiplicative penalties, particularly when both are zero. The expression itself is legible. |
| WRS Equation (13) | Printed equation is `Σ(X_i×X_i)/n`. Variable definitions and worked calculation instead use `W_i×R_i`. Intended formula is unresolved. | Original equation text in Section 2.3.2.1.4.2; Table 27; worked example result `0.5625`; cached page estimate 29. | **Yes.** The manuscript's equation and its own definitions/example conflict. |
| Action at WRS = 0.75 | The embedded rule assigns both Adjust and Reopt at equality. Tables 30 and 34 classify equality as High and associate it with the high-risk response. No unique action is specified by the graphic. | Original embedded `word/media/image15.png` (visual exhibit above), Table 30, Table 34; cached page estimate 30 for the graphic. | **Yes.** Select a single boundary/action rule and reconcile the diagram with the tables. |

## Closeout

Equation (4)'s symbols and structure and the literal Equation (13) text can be recovered from the original DOCX objects/content. The WRS example and action-threshold materials contradict those literal expressions/ranges. The image exhibit provides visual evidence for the overlapping `0.75` condition. Fresh Word-rendered page screenshots could not be produced in this environment, and the manuscript page numbers remain subject to confirmation in Word. No mathematical correction is proposed as approved, and no implementation is authorized by this verification.
