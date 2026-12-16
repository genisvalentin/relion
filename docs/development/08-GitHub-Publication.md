# GitHub publication — verified

Repository: https://github.com/genisvalentin/relion

Original upstream: https://github.com/3dem/relion. Default branch: `relion-opt` (v16 code plus publication documentation); real upstream `master` is unchanged.

## Completed and verification

- API and SSH account: `genisvalentin`; fork parent and push/admin access verified.
- All 164 source branches and 41 source tag objects are preserved at exact original SHAs. The old local `master` is mapped to `development-history/source-master`; fork `master` remains genuine upstream.
- 25 recovered dangling commits and 2 obsolete annotated tag objects are preserved under explicitly historical namespaces; they are not accepted releases.
- Full live and retired audit-vault Git histories and current documentation snapshots are preserved. Historical experiment drivers and reusable testbed sources are included; raw datasets/maps, generated outputs, dependencies and build artifacts are excluded.
- 142 live issue notes imported: 11 open and 131 closed. IDs, decisions and original metadata retained. One continuation comment holds the oversized D4 record; all full issue bodies were reconstructed and hash-verified against the import payloads.
- 16 releases (`relion-opt-v1` through `relion-opt-v16`) created with historical notes and original exact tags. Six retained tested source archives plus six checksum files uploaded; all 12 assets downloaded and independently hash-verified. Older original delivery archives are not retained; their tagged GitHub source downloads remain available. Draft artifacts were not promoted.
- Source code/build files/tests are identical to v16. Only root README navigation and publication documentation were added. Original authorship/commit IDs were not rewritten; new publication commits use the verified account name and GitHub noreply email.
- Fresh clone: measurement toolkit self-test 19/19 PASS; cloned dry-run result separately read back and verified. Test intermediates were explicitly cleaned. No new RELION scientific/GPU qualification is implied.
- Credential-pattern scan of publication content and commit/tag messages: no high-confidence matches; Git object integrity passed. This is a targeted scan, not a guarantee that arbitrary sensitive prose cannot exist.
- Existing E1 dirty frontmatter has invalid `state: "[[Issues.base]]"`. The source is preserved verbatim; GitHub uses its committed backlog/open state. Vault checker fails only on that inherited invalid state/schema; unrelated edits were not silently repaired.
- GitHub issue/release timestamps are import timestamps. Historical dates remain in bodies/metadata; no backdated events or authors were fabricated.
- Fork GitHub Actions remain disabled to avoid running historical workflows. No upstream pull request was opened.
- Future source pushes: remote `github` in `/opt/relion-opt-tools/testbed/src/relion` points to this fork; `origin` remains the original local pristine source. Effective new source commit identity is `Genis Valentin <78228920+genisvalentin@users.noreply.github.com>`. Push work branches explicitly; do not overwrite upstream master.

Machine-readable mapping: [github-migration.json](github-migration.json). Repository verification receipts are under `docs/github-*-verification.json`; publication scripts are under `development/publication-tools/`.

## Issue crosswalk

| Local ID | GitHub issue | State | Decision |
|---|---|---|---|
| A0 | [#1](https://github.com/genisvalentin/relion/issues/1) | closed | accept |
| A1 | [#2](https://github.com/genisvalentin/relion/issues/2) | closed | accept |
| A2-HYBRID | [#3](https://github.com/genisvalentin/relion/issues/3) | closed | reject |
| A2 | [#4](https://github.com/genisvalentin/relion/issues/4) | closed | accept |
| A3-SINGLE | [#5](https://github.com/genisvalentin/relion/issues/5) | closed | accept |
| A3 | [#6](https://github.com/genisvalentin/relion/issues/6) | closed | accept |
| A4 | [#7](https://github.com/genisvalentin/relion/issues/7) | closed | reject |
| A5 | [#8](https://github.com/genisvalentin/relion/issues/8) | closed | reject |
| A6-BIN | [#9](https://github.com/genisvalentin/relion/issues/9) | closed | reject |
| A6 | [#10](https://github.com/genisvalentin/relion/issues/10) | closed | reject |
| A7 | [#11](https://github.com/genisvalentin/relion/issues/11) | closed | accept |
| A8 | [#12](https://github.com/genisvalentin/relion/issues/12) | closed | reject |
| A9 | [#13](https://github.com/genisvalentin/relion/issues/13) | closed | accept |
| B0 | [#14](https://github.com/genisvalentin/relion/issues/14) | closed | reject |
| B1 | [#15](https://github.com/genisvalentin/relion/issues/15) | closed | reject |
| B2 | [#16](https://github.com/genisvalentin/relion/issues/16) | closed | reject |
| B3 | [#17](https://github.com/genisvalentin/relion/issues/17) | closed | reject |
| B4 | [#18](https://github.com/genisvalentin/relion/issues/18) | closed | reject |
| C1 | [#19](https://github.com/genisvalentin/relion/issues/19) | closed | accept |
| D0 | [#20](https://github.com/genisvalentin/relion/issues/20) | closed | park |
| D1 | [#21](https://github.com/genisvalentin/relion/issues/21) | closed | park |
| D2 | [#22](https://github.com/genisvalentin/relion/issues/22) | closed | accept |
| D3 | [#23](https://github.com/genisvalentin/relion/issues/23) | closed | reject |
| D4 | [#24](https://github.com/genisvalentin/relion/issues/24) | closed | reject |
| D5 | [#25](https://github.com/genisvalentin/relion/issues/25) | closed | park |
| D6 | [#26](https://github.com/genisvalentin/relion/issues/26) | closed | park |
| E0 | [#27](https://github.com/genisvalentin/relion/issues/27) | open | pending |
| E1 | [#28](https://github.com/genisvalentin/relion/issues/28) | open | pending |
| E2 | [#29](https://github.com/genisvalentin/relion/issues/29) | closed | reject |
| G0 | [#30](https://github.com/genisvalentin/relion/issues/30) | closed | supersede |
| H1 | [#31](https://github.com/genisvalentin/relion/issues/31) | closed | accept |
| H10 | [#32](https://github.com/genisvalentin/relion/issues/32) | closed | accept |
| H11 | [#33](https://github.com/genisvalentin/relion/issues/33) | closed | accept |
| H13 | [#34](https://github.com/genisvalentin/relion/issues/34) | closed | accept |
| H15 | [#35](https://github.com/genisvalentin/relion/issues/35) | closed | accept |
| H2 | [#36](https://github.com/genisvalentin/relion/issues/36) | closed | accept |
| H3 | [#37](https://github.com/genisvalentin/relion/issues/37) | closed | reject |
| H4 | [#38](https://github.com/genisvalentin/relion/issues/38) | closed | accept |
| H5 | [#39](https://github.com/genisvalentin/relion/issues/39) | closed | accept |
| H6 | [#40](https://github.com/genisvalentin/relion/issues/40) | closed | accept |
| H7 | [#41](https://github.com/genisvalentin/relion/issues/41) | closed | accept |
| H8 | [#42](https://github.com/genisvalentin/relion/issues/42) | closed | accept |
| H9 | [#43](https://github.com/genisvalentin/relion/issues/43) | closed | reject |
| I01 | [#44](https://github.com/genisvalentin/relion/issues/44) | closed | accept |
| I02 | [#45](https://github.com/genisvalentin/relion/issues/45) | closed | accept |
| I04 | [#46](https://github.com/genisvalentin/relion/issues/46) | closed | accept |
| I06 | [#47](https://github.com/genisvalentin/relion/issues/47) | closed | accept |
| I07 | [#48](https://github.com/genisvalentin/relion/issues/48) | closed | accept |
| I10 | [#49](https://github.com/genisvalentin/relion/issues/49) | closed | accept |
| I12 | [#50](https://github.com/genisvalentin/relion/issues/50) | closed | accept |
| I14 | [#51](https://github.com/genisvalentin/relion/issues/51) | closed | accept |
| I16 | [#52](https://github.com/genisvalentin/relion/issues/52) | closed | accept |
| I17 | [#53](https://github.com/genisvalentin/relion/issues/53) | closed | accept |
| I21 | [#54](https://github.com/genisvalentin/relion/issues/54) | closed | accept |
| I22 | [#55](https://github.com/genisvalentin/relion/issues/55) | closed | reject |
| I23 | [#56](https://github.com/genisvalentin/relion/issues/56) | closed | accept |
| I24 | [#57](https://github.com/genisvalentin/relion/issues/57) | closed | accept |
| I25 | [#58](https://github.com/genisvalentin/relion/issues/58) | closed | accept |
| I26 | [#59](https://github.com/genisvalentin/relion/issues/59) | closed | reject |
| I27 | [#60](https://github.com/genisvalentin/relion/issues/60) | closed | accept |
| I28 | [#61](https://github.com/genisvalentin/relion/issues/61) | closed | accept |
| I30 | [#62](https://github.com/genisvalentin/relion/issues/62) | closed | accept |
| I32 | [#63](https://github.com/genisvalentin/relion/issues/63) | closed | reject |
| I34 | [#64](https://github.com/genisvalentin/relion/issues/64) | closed | accept |
| I38 | [#65](https://github.com/genisvalentin/relion/issues/65) | closed | accept |
| I40 | [#66](https://github.com/genisvalentin/relion/issues/66) | closed | accept |
| I43 | [#67](https://github.com/genisvalentin/relion/issues/67) | closed | reject |
| I46 | [#68](https://github.com/genisvalentin/relion/issues/68) | closed | supersede |
| I47 | [#69](https://github.com/genisvalentin/relion/issues/69) | closed | reject |
| I48 | [#70](https://github.com/genisvalentin/relion/issues/70) | closed | reject |
| I49 | [#71](https://github.com/genisvalentin/relion/issues/71) | closed | accept |
| I50 | [#72](https://github.com/genisvalentin/relion/issues/72) | closed | accept |
| I51 | [#73](https://github.com/genisvalentin/relion/issues/73) | closed | reject |
| I52 | [#74](https://github.com/genisvalentin/relion/issues/74) | closed | accept |
| I53 | [#75](https://github.com/genisvalentin/relion/issues/75) | closed | supersede |
| I54 | [#76](https://github.com/genisvalentin/relion/issues/76) | closed | accept |
| I55 | [#77](https://github.com/genisvalentin/relion/issues/77) | closed | accept |
| I56 | [#78](https://github.com/genisvalentin/relion/issues/78) | closed | accept |
| I57 | [#79](https://github.com/genisvalentin/relion/issues/79) | closed | accept |
| I58 | [#80](https://github.com/genisvalentin/relion/issues/80) | closed | reject |
| I59 | [#81](https://github.com/genisvalentin/relion/issues/81) | closed | accept |
| I60 | [#82](https://github.com/genisvalentin/relion/issues/82) | closed | accept |
| I61 | [#83](https://github.com/genisvalentin/relion/issues/83) | closed | accept |
| I62 | [#84](https://github.com/genisvalentin/relion/issues/84) | closed | accept |
| I63 | [#85](https://github.com/genisvalentin/relion/issues/85) | closed | accept |
| I64 | [#86](https://github.com/genisvalentin/relion/issues/86) | closed | accept |
| I65 | [#87](https://github.com/genisvalentin/relion/issues/87) | closed | accept |
| I66 | [#88](https://github.com/genisvalentin/relion/issues/88) | closed | accept |
| I67 | [#89](https://github.com/genisvalentin/relion/issues/89) | closed | accept |
| I68 | [#90](https://github.com/genisvalentin/relion/issues/90) | closed | park |
| I69 | [#91](https://github.com/genisvalentin/relion/issues/91) | closed | park |
| I70 | [#92](https://github.com/genisvalentin/relion/issues/92) | closed | accept |
| I71 | [#93](https://github.com/genisvalentin/relion/issues/93) | closed | accept |
| I72 | [#94](https://github.com/genisvalentin/relion/issues/94) | closed | accept |
| I73 | [#95](https://github.com/genisvalentin/relion/issues/95) | closed | park |
| I74 | [#96](https://github.com/genisvalentin/relion/issues/96) | closed | park |
| I75 | [#97](https://github.com/genisvalentin/relion/issues/97) | closed | reject |
| I76 | [#98](https://github.com/genisvalentin/relion/issues/98) | closed | park |
| I77 | [#99](https://github.com/genisvalentin/relion/issues/99) | closed | accept |
| I78 | [#100](https://github.com/genisvalentin/relion/issues/100) | closed | accept |
| I79 | [#101](https://github.com/genisvalentin/relion/issues/101) | closed | accept |
| I80 | [#102](https://github.com/genisvalentin/relion/issues/102) | closed | park |
| I81 | [#103](https://github.com/genisvalentin/relion/issues/103) | open | pending |
| I82 | [#104](https://github.com/genisvalentin/relion/issues/104) | closed | accept |
| I83 | [#105](https://github.com/genisvalentin/relion/issues/105) | open | pending |
| I84 | [#106](https://github.com/genisvalentin/relion/issues/106) | closed | park |
| I85 | [#107](https://github.com/genisvalentin/relion/issues/107) | closed | accept |
| I86 | [#108](https://github.com/genisvalentin/relion/issues/108) | closed | accept |
| I87 | [#109](https://github.com/genisvalentin/relion/issues/109) | open | pending |
| I88 | [#110](https://github.com/genisvalentin/relion/issues/110) | closed | accept |
| I89 | [#111](https://github.com/genisvalentin/relion/issues/111) | closed | park |
| I90 | [#112](https://github.com/genisvalentin/relion/issues/112) | closed | reject |
| I91 | [#113](https://github.com/genisvalentin/relion/issues/113) | closed | accept |
| I92 | [#114](https://github.com/genisvalentin/relion/issues/114) | closed | accept |
| I93 | [#115](https://github.com/genisvalentin/relion/issues/115) | closed | accept |
| I94 | [#116](https://github.com/genisvalentin/relion/issues/116) | closed | park |
| I95 | [#117](https://github.com/genisvalentin/relion/issues/117) | open | pending |
| K1 | [#118](https://github.com/genisvalentin/relion/issues/118) | closed | accept |
| K2 | [#119](https://github.com/genisvalentin/relion/issues/119) | closed | accept |
| K3 | [#120](https://github.com/genisvalentin/relion/issues/120) | closed | supersede |
| POL-M01 | [#121](https://github.com/genisvalentin/relion/issues/121) | closed | accept |
| POL-M02 | [#122](https://github.com/genisvalentin/relion/issues/122) | closed | accept |
| POL-M03 | [#123](https://github.com/genisvalentin/relion/issues/123) | closed | accept |
| POL-M04 | [#124](https://github.com/genisvalentin/relion/issues/124) | open | pending |
| POL-M05 | [#125](https://github.com/genisvalentin/relion/issues/125) | open | pending |
| POL-M06 | [#126](https://github.com/genisvalentin/relion/issues/126) | closed | park |
| POL-M07 | [#127](https://github.com/genisvalentin/relion/issues/127) | open | pending |
| POL-M08 | [#128](https://github.com/genisvalentin/relion/issues/128) | open | pending |
| POL-M09 | [#129](https://github.com/genisvalentin/relion/issues/129) | open | pending |
| Q0 | [#130](https://github.com/genisvalentin/relion/issues/130) | closed | accept |
| Q1 | [#131](https://github.com/genisvalentin/relion/issues/131) | closed | reject |
| Q2 | [#132](https://github.com/genisvalentin/relion/issues/132) | closed | accept |
| Q5 | [#133](https://github.com/genisvalentin/relion/issues/133) | closed | accept |
| Q5b | [#134](https://github.com/genisvalentin/relion/issues/134) | closed | accept |
| Q6 | [#135](https://github.com/genisvalentin/relion/issues/135) | closed | accept |
| R1 | [#136](https://github.com/genisvalentin/relion/issues/136) | closed | reject |
| S1 | [#137](https://github.com/genisvalentin/relion/issues/137) | closed | reject |
| S2 | [#138](https://github.com/genisvalentin/relion/issues/138) | closed | reject |
| S3 | [#139](https://github.com/genisvalentin/relion/issues/139) | closed | reject |
| T1 | [#140](https://github.com/genisvalentin/relion/issues/140) | closed | reject |
| T2 | [#141](https://github.com/genisvalentin/relion/issues/141) | closed | reject |
| X1 | [#142](https://github.com/genisvalentin/relion/issues/142) | closed | reject |

## Release crosswalk

| Tag | GitHub release | Exact commit | Uploaded assets |
|---|---|---|---|
| `relion-opt-v1` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v1) | `ac37b9d83430d4f4ade8265adea1c06aa3f90c16` | 0 |
| `relion-opt-v2` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v2) | `c1424c86df508d99f4d008b0228553b6aa442331` | 0 |
| `relion-opt-v3` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v3) | `7f4a018db1bdafdab9ca10ceebf6009350329903` | 0 |
| `relion-opt-v4` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v4) | `b9a7673b33dd2c8fbbcfc2e0baf88d4653d0c178` | 0 |
| `relion-opt-v5` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v5) | `717ec45879dc5ba616a57578d2a80a8b5420471f` | 0 |
| `relion-opt-v6` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v6) | `a8add8f37203e99618244e194a67cc030b443461` | 0 |
| `relion-opt-v7` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v7) | `a2456f26bb71609dec443f828fd198a417a6bd48` | 0 |
| `relion-opt-v8` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v8) | `d297a0b1a8d321d29ccf4caa05bcf0179c2c5ae3` | 0 |
| `relion-opt-v9` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v9) | `3aa22d60c0b1a18e7990354980a0ae44d2e647df` | 0 |
| `relion-opt-v10` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v10) | `3b5f1654c19226f79a765a97ff484d834c02de19` | 0 |
| `relion-opt-v11` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v11) | `3701edccc2592562e76692584e1d1fb82933dc52` | 2 |
| `relion-opt-v12` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v12) | `d2f7f0a03d2ff7d7f5989c850ceb91631d458c0e` | 2 |
| `relion-opt-v13` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v13) | `5119645236dad3e59ba3e5432452261801a40655` | 2 |
| `relion-opt-v14` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v14) | `40481766e428415c70441417dc0f252c74285eb7` | 2 |
| `relion-opt-v15` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v15) | `8fd32445bd98e47bb8c6f15a1062746e25c9034f` | 2 |
| `relion-opt-v16` | [release](https://github.com/genisvalentin/relion/releases/tag/relion-opt-v16) | `8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc` | 2 |

## v17–v20 publication — prepared, blocked (no network), 2026-12-16

Requested by the user: publish the relevant issues, merge a pull request and publish the v20 release. Everything is prepared in the idempotent script `/workspace/projects/RELION-opt/publish-v20.py` (journal `publish-v20-journal.jsonl`, result `publish-v20.json`).

- **Refs:** pushes `release/relion-opt-v17…v20` and the annotated tags without force, then verifies the peeled SHAs.
- **Issues:**
  - Creates [[I99]], [[I100]], [[POL-M10]] and [[POL-M11]], which are not yet on GitHub.
  - Updates and closes POL-M04 #124, POL-M05 #125, POL-M07 #127, POL-M08 #128 and POL-M09 #129 from the committed vault.
  - State reasons: `completed` for accept, `not_planned` for park.
- **PR:** `release-pr/relion-opt-v20` from `github/relion-opt`, with a `--no-ff` merge of `relion-opt-v20` and a `docs/development` snapshot of the committed vault. The PR is opened, merged and `mergedAt` is verified. A merge conflict stops the script for manual resolution.
- **Releases:** v17–v20 with tarball and `.sha256`, plus the R430 sbatch for v20. Every asset is downloaded back and hash-verified. v20 is set as latest.

**Blocker (2026-12-16):** the container had no outbound network. DNS failed for github.com, and TCP to 140.82.121.4:443, the university nameservers and 8.8.8.8 all timed out. Nothing has been pushed or created on GitHub yet. Rerun `python3 publish-v20.py` when the network is back, then record the issue, PR and release numbers here.
