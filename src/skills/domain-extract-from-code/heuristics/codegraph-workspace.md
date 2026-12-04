# A codegraph discovery workspace

Load this file when the repository holds `.codegraph/discovery.json` at its
root: the state of a **discovery walk** run with the `codegraph` plugin
(`/codegraph:discover`). The walk has done the free work already — models,
dossiers, chains, hotspots — and, at its step 5, asked the person whether to
pay for `codegraph explain`. At its step 6 it lowers the model and those answers
into an `observed` `.domain` with `codegraph domain`, and hands that file to
this skill. This file says where to find what it left and what to take from
it. The lowered file is the starting point: read
`heuristics/codegraph-lowered.md` for how to work from it.

You **read** the workspace and never write in it, never re-extract a model,
never re-run the walk's queries. Your outputs stay in `specy/`, as always.

---

## 1. Where the artifacts are

Look in this order, and take the first that exists:

1. **`.codegraph/`** — the walk's workspace;
2. **`specy/codegraph/`** — where this skill puts its own;
3. any other `*.insights.jsonl` in the repository, or a file the user names.

In `.codegraph/`, per source root (`corpus.roots[].name` in `discovery.json`,
`main` for the main code; a `test` root is evidence of behaviour, not the
model):

| Artifact | File |
|---|---|
| the model | `.codegraph/<root>.jsonl` (its store `<root>.db` is a cache) |
| the insights side-car | `.codegraph/<root>.insights.jsonl`, exported from the store `<root>.insights.db` |
| the dossiers | `.codegraph/<root>.domain-facts.json` (step 6 of the walk) |
| **the lowered model** | `.codegraph/<root>.domain` (step 6), named by `steps.domain.findings.model` |
| what the lowering left out | `.codegraph/reports/<root>.domain-summary.txt`: its stderr, the counts by reason |
| the contexts file, when a person kept one | `.codegraph/<root>.contexts.json` (`codegraph.contexts/1`) |
| the source root | `corpus.roots[].src`, relative to the repository |

- **A lowered model is there:** start from it
  (`heuristics/codegraph-lowered.md`). Its anchors are relative to the
  source root.
- **explain's store or side-car is there, and no lowered model:** step 6 has
  not lowered it. Tell the user to run the walk's step 6
  (`/codegraph:discover-6-domain`), which runs `codegraph domain` and hands
  the file back to this skill. Do not lower into the workspace yourself, and
  do not rebuild a domain model from the records by hand. If the user would
  rather go on without it, read the dossiers and the source, as for a
  corpus with no explanation.
- **A side-car missing beside a model** means step 5 ran no explanation: read
  the dossiers and the source, as `heuristics/codegraph.md` says for that
  case.

---

## 2. What to take from `discovery.json`

Each finding carries a `kind` (`declared`, `derived`, `co-change`,
`explanation`, `said`…) and an `anchor`; a `said` finding is what a person
said, and it overrides a reading.

- **The excluded paths** — `corpus.excluded[]`: generated, vendored or test
  data, each with who excluded it. Emit no element from them; list them in
  `gaps.report` as not looked at.
- **The names a person gave** — every finding of kind `said`, above all
  under `steps.stimuli.findings.useCases` (the business name of a use case)
  and `steps.domain.findings.toConfirm`. They are the ubiquitous language:
  use them for operation labels, command names and descriptions, and quote
  them in a `// NOTE: named by {said}` where they replace a code name. A name
  the walk only *proposed* stays a proposal.
- **The hotspot ranks** — `steps.activity.findings.hotspots[].value[]`: each
  file with its revisions and its rank in four families (`classic`,
  `branchy`, `tangled`, `fragile`). They order the refactoring report (§4).
- **The verdicts** — `steps.domain.findings.verdicts`, when the walk wrote
  them before handing over: per module, domain, application, infrastructure
  or undecided, from purity, position in the chains and invariant evidence.
  A prior for Decision Test 2, never a substitute for it.
- **The lowered model** — `steps.domain.findings.model`: the path of
  `<root>.domain`, its elements by kind, its findings by code, what was not
  lowered. The boundaries file it was lowered with, when there was one, is
  `steps.meaning.boundaries` (relative to `.codegraph/`).
- **The open questions** — `questions[]` with `status: "open"`: copy those
  of steps `stimuli`, `meaning` and `domain` into `gaps.report`.
- **The commit** — `corpus.commit`: if it is not `git rev-parse HEAD`, say by
  how many commits the artifacts lag, before citing any line.

---

## 3. The cost question was asked there

Step 5 of the walk is where the person decided what to pay for. Its answer
is in the state:

- `spend[]` holds the runs paid, as the command reported them (provider,
  model, calls, dollars), and `steps.meaning.findings.run` the scope and the
  person's answer (a `said` finding).
- **A run in `spend`, or a no in `run`, is the answer.** Do not ask again
  for that scope, and do not run `codegraph explain` on your own: use the
  records that exist. Say in the reconnaissance summary which it was.
- **Only a scope wider than the one decided** — units the walk did not
  explain and you need — is a new question: ask it as
  `heuristics/codegraph.md` says, before any call.
- An `explanation` finding with `origin: "session"` is the walk's own
  reading of a type, not a record: confirm it in the source like any
  inference.

---

## 4. Weighing the refactoring report

The report is static: a smell is a smell wherever it sits. With the hotspot
ranks:

- give each smell the best rank, in any family, of the file its construct
  comes from (the `// source:` file, matched to the hotspot's `file`, which
  is relative to the repository);
- sort the report by that rank, the unranked last, and add a `Hotspot` column
  (`{family} #{rank}`, or `-`);
- a smell in the top five is a refactoring to propose now; one in a file the
  history barely touched is a note.

Without hotspot ranks (no history, a shallow clone), say so in the report's
header and keep the order by severity.
