# ADR-0022 — Release speed and proportionate release gates

Status: **Accepted (maintainer decision, 2026-12-13).** Documentation and policy only. Changes no product code,
runtime, published terms, App Store Connect entry or production data.

Relates to: `AGENTS.md`, `docs/V1_APP_STORE_RELEASE_GATE.md`, `docs/SECURITY_RELEASE_GATE.md`,
`docs/RELEASE_CHECKLIST.md`, `docs/DATA_POLICY.md`, ADR-0006/0012/0017/0018 (publication, evidence, precision),
ADR-0007/0014 (reports).

## 1. Context

Release work accumulated self-imposed gates on top of legal, privacy, security and App Store requirements:
per-row maintainer approvals (about 20), device matrices for every state, a data-addition freeze, full-inventory
data audits and verification-only feature work. v1.0 has stayed `SUBMISSION: BLOCKED` since October 2026 while the
service delivers no public value. The largest single blocker is shipping text-only new-place reports in v1.0 (G23),
which pulls UGC terms, App Attest, retention and moderation operations into the first release.

## 2. Decision

### 2.1 What is never relaxed

- Law (including tobacco-related rules), privacy/personal-information protection, listing rights/licences and
  attribution, serious security (secrets, auth fail-closed, transport, injection/DoS bounds).
- The non-negotiable product rules and cross-cutting invariants in `AGENTS.md` (unknown is not false, host existence
  is not evidence, approximate is visibly approximate, no inferred `openNow`/tobacco type).
- App Store answers (privacy labels, age rating, export, content rights) describe what the shipped build actually does.
- **No false PASS.** An unobserved item is OPEN, deferred with a reason, or accepted as a risk — never `DONE`/`PASS`.

### 2.2 How gates are judged

Each gate row is classified as:

| Class | Meaning | Effect |
| --- | --- | --- |
| **Required** | Law, privacy, rights, serious security, App Store rule, or a feature visibly broken for a basic user flow | Blocks submission |
| **Post-release** | Improves quality but a failure is low-impact, recoverable, or visible to us before users are harmed | Recorded with reason + residual risk + follow-up; does not block |
| **Retired** | Duplicates another gate or exists only to verify a capability not shipped in this release | Removed or pointed to the gate that covers it |

Decisions weigh, besides quality: development effort, operating burden (one-person operation), practical value to
users (published place count, UX) and time to release. A low-risk issue does not stop unrelated work.

### 2.3 Working rules

1. Reuse existing evidence, tests and approvals; re-run only what a change could have broken.
2. Do not build features whose only purpose is to verify another feature.
3. Batch approvals into one maintainer sign-off per work unit (one release, one source batch).
4. Prefer publishing with honest uncertainty (unknown hours/conditions, approximate location) over not publishing,
   as long as listing rights and law are met.
5. Deferring an item requires: reason, residual risk, and the trigger/time at which it is revisited.

### 2.4 v1.0 scope consequence

v1.0 ships **browse-first**: map, nearby, destination search, detail, Watch and widgets. The existing report
capability stays in the code and server, **unavailable** until its own gate (G23, D1–D12, P03) is met. It is
activated later by a separate decision and, where the binary's data paths change, a matching privacy update.
This is only valid if the shipped binary collects nothing report-related while reports are unavailable; see
`docs/V1_APP_STORE_RELEASE_GATE.md` §1.1 for the checked collection paths and remaining risks.

### 2.5 Data

The 2026-10-24 data-addition freeze is lifted. Sources are added by **per-source rights review + batched maintainer
approval** (`docs/DATA_POLICY.md` "Batched source approval"). Restaurants, hotels and commercial facilities are in scope
when a reviewed source evidences a smoking place there; their existence alone still proves nothing.

## 3. Consequences

- `V1_APP_STORE_RELEASE_GATE.md` lists Required rows only as blockers; deferred rows carry reason and residual risk.
- The security gate keeps every implemented control and its regression tests; release-time evidence is consolidated
  into one signed-build run and one provider/privacy check.
- More risk is accepted on UX polish, accessibility depth and rare device states, in exchange for earlier release.
  These risks are listed, not hidden.
- If a deferred item later turns out to affect law, privacy, rights or security, it becomes Required again.
