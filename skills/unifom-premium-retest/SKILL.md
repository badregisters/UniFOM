---
name: unifom-premium-retest
description: Retest YouTube Premium branding and region badges on UniFOM media-group nodes using the isolated OpenClash UTM and signed-in test Chrome. Use for scheduled retests, node-by-node evidence, or validating a proposed media allowlist.
---

# UniFOM Premium Retest

Read `docs/HANDOFF_YOUTUBE_PREMIUM.md` in the UniFOM checkout before touching the lab.

1. Snapshot the live media group and provider ownership through read-only APIs. Deduplicate by provider and exact node name. Keep the current group separate from any excluded nodes explicitly requested for retesting.
2. Verify the isolated UTM identity, test proxy and controller endpoints, Chrome test profile and existing YouTube sign-in. Confirm a known-good node gives both a signed-in page and a matching live YouTube connection chain on the lab. Never switch the production selector, use daily Chrome, or handle browser cookies.
3. For each node, select it using the lab controller, read back the selection, drain only lab connections, and navigate directly to YouTube in a new test Chrome tab. Confirm the signed-in page and the same node in a fresh YouTube chain before recording the logo and adjacent region badge. Close the test tab before the next node.
4. Record Premium with matching badge, mismatched badge, missing badge, stable signed-in page without Premium, conflicting valid attempts, or indeterminate. Retry ambiguous results once after checking the likely cause; do not invent a region or treat an unverified result as a failure. Keep attempts rather than overwriting conflicts.
5. Report node-by-node findings and changes from the baseline. Malware warnings, sign-in requirements, tool access failures, and failure of the known-good control are reasons to stop the affected batch and report the blocker. A scheduled run never edits or publishes configuration.

The homepage logo is the agreed proxy for membership behavior. It does not test background playback or offline downloads.
