<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- SPDX-FileCopyrightText: Netresearch DTT GmbH -->

# Selecting PHPUnit failure evidence

**Status** Proposed · 2026-12-02

## Decision

Keep ordinary test output available as the default. Defer an automatic
first-failure selector, a JUnit-first helper with log fallback, and Headroom
compression of either the console log or its selected lines.

## Cases and method

The first task required the process status, first failing test, cause, original
evidence and counters. A rerun produced console and JUnit output together for
a type error (989 tests, 131 errors), then for a held-out test class (31 tests,
6 errors). A separate reconstruction reproduced a missing Git author identity
(one test, one failure). Test identities and diagnostic text were checked
against the source before anonymization. For the large suite, the source
console output measured 14,764 text tokens. The anonymized replay used about
4,077, with simplified secondary diagnostics. This task measured diagnosis of
the first failure.

Each variant ran twice per case in counterbalanced order with identical tasks,
a fresh Claude Code 2.1.334 process (`claude-haiku-5-5`, low effort) and a
Bash tool that could reread the original. Cache reads and writes were zero.
The console selector kept the status, first numbered test identity, next two
diagnostic lines and summary. The XML projection joined the process exit code
to the first test case with an error or failure, its diagnostic and suite
counts. It fell back to the console selector when XML was unavailable.
Initial output is the sum of `o200k_base` text tokens for six first views.
Task total is provider-reported fresh input plus output over all attempts and
rereads. Exact scoring required precisely the requested content in each field.

| First view | Initial output | Task total | Original reads | Exact | Tokens per exact answer |
| --- | ---: | ---: | ---: | ---: | ---: |
| Console | 9,602 | 71,581 | 0 | 4/6 | 17,895 |
| Last 40 lines and exit status | 1,326 | 88,518 | 4 | 3/6 | 29,506 |
| Selected console lines | 330 | 55,621 | 0 | 3/6 | 18,540 |
| JUnit projection and exit status | 438 | 55,831 | 0 | 5/6 | 11,166 |
| Headroom on console | 842 | 86,963 | 4 | 1/6 | 86,963 |
| Headroom after selection | 330 | 55,524 | 0 | 0/6 | Undefined |

All six answers in each arm contained the required values in their respective
fields. Extra material could still fail exact scoring. For example, one JUnit
answer included diagnosis and stack text in the test-name field. Selection
and JUnit each saved about 22% against console on this task. JUnit cost 210
tokens more in total than selected console lines and delivered two more exact
answers. The last 40 lines of the large suite omitted the first failure.

## Counterexample requiring the complete diff

A separate recorded functional run had six failures in six tests. The task
asked for the expected and actual strings from the first failure. The first
two diagnostic lines gave the comparison and diff header, while the values
appeared farther down. The replay preserved this order and anonymized the
values. No JUnit artifact survived, so the JUnit helper used its log fallback.

| First view | Task total (two attempts) | Original reads | Exact |
| --- | ---: | ---: | ---: |
| Console | 24,582 | 1 | 2/2 |
| Last 40 lines and exit status | 27,910 | 2 | 2/2 |
| Selected console lines | 26,775 | 2 | 2/2 |
| JUnit helper using console fallback | 26,719 | 2 | 2/2 |

The selected view cost 2,193 more tokens (+8.9%) than console for the same
two exact diagnoses. This case tests the fallback. It gives no measurement
of JUnit XML for a multiline diff.

## Consequences and review criteria

- **Native selection and tail.** The selector matched numbered test names
  containing `::` to avoid mistaking numbered runner warnings for failures.
  A short prefix still lost the compared values. Revisit when a candidate
  preserves complete multiline comparisons and the first failure outside the
  tail. On held-out examples of both, compare exact answers and cost including
  rereads against the full console path.
- **JUnit.** Revisit when independent failures have paired XML and console
  artifacts, including a complete multiline comparison. Include a missing-XML
  case. Compare exact test identity, evidence and end-to-end cost against both
  direct console and native selection before adopting another helper.
- **Headroom.** Version 0.45.0 removed the status, test name and diagnosis
  from the long console fixture. After selection the text was identical to
  the selector's output, so differences between model answers on that input
  do not measure a compression effect. Revisit either insertion point when it
  actually reduces text while retaining those fields and the diff values.
  Then measure total tokens per exact answer on the same held-out cases.
