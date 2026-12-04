# Codegraph-assisted extraction

Load this file when the project already holds codegraph artifacts (a lowered
`.domain`, a `*.insights.jsonl` side-car, a `domain-facts.json`), **or** when
the `codegraph` CLI is reachable and the corpus is in a language it extracts
(Java, C#, TypeScript, Elixir, Ruby, Python). Codegraph turns the codebase
into machine-readable artifacts you read **instead of** opening every class:

| Artifact | What it is | Evidence weight |
|---|---|---|
| a lowered `.domain` (`codegraph domain`) | The code model and explain's checked answers printed as a domain model at the `observed` level: every element and clause with its evidence anchor and its basis (`declared`, `derived`, `claimed`, `said`), `opaque "…"` where the language had no word, `// FINDING:` where the two sources disagree or one is missing. Written deterministically, with no model call. | **The starting point**: per basis, `heuristics/codegraph-lowered.md` §2 |
| `domain-facts.json` | One dossier per corpus type: fields with declared types, annotations with their written arguments, every operation's calls / field accesses / throw sites, supertypes, framework stereotypes and DI wiring, module imports. A **join of facts the extractor declared**: nothing interpreted. | **Production code** (Decision Test 1: yes) |
| `model.insights.jsonl` | One record per operation, type and module, produced by a language model that walked the graph bottom-up: a prose `description` and a structured block of answers in the Specy vocabulary. It is the export of the store `model.insights.db`, which `codegraph domain` reads. | **Inference**: the lowering keeps the answers whose references pass its checks; you never map a block to a construct by hand |

The source tree stays the last word: every element and every record carries
the file and the span it came from, so a doubtful claim is one `sed -n` away.

The insights are what `codegraph explain` wrote. That command calls a model
once per operation, type and module: it is **the one step here that costs money
and sends source code to a provider**. Everything else in §1, the lowering
included, runs on this machine and costs nothing.

---

## 1. Finding the insights, or producing them

A **lowered `.domain`** comes first: one the user gives, one the discovery
workspace names, or one in `specy/codegraph/`. With it, read
`heuristics/codegraph-lowered.md` and start from it; the rest of this section
is not needed.

A **discovery workspace** comes next: when `.codegraph/discovery.json` exists
at the repository root, read `heuristics/codegraph-workspace.md`. Its models,
side-cars, dossiers and lowered file are read where they lie, in
`.codegraph/`, then `specy/codegraph/`, then any `*.insights.jsonl`; nothing
below is run again, and the cost question it answered is not asked twice.

Start with these two checks, both of them, before concluding anything:

```bash
# 1. an existing result: a lowered model, then a side-car
grep -rl --include='*.domain' -m1 '^// A domain model lowered by codegraph' . 2>/dev/null | grep -v node_modules
ls specy/codegraph/*.insights.jsonl 2>/dev/null
find . -name '*.insights.jsonl' -not -path '*/node_modules/*' -not -path './.git/*' 2>/dev/null
# 2. the tools: $CODEGRAPH_HOME/bin first, then the PATH. `which codegraph` alone is not the test
tool() { local t="${CODEGRAPH_HOME:+$CODEGRAPH_HOME/bin/$1}"; if [ -n "$t" ] && [ -x "$t" ]; then echo "$t"; else command -v "$1" || true; fi; }
CG=$(tool codegraph)
EX=$(tool codegraph-typescript)      # the extractor of the corpus: codegraph-java | codegraph-csharp | codegraph-typescript | codegraph-elixir | codegraph-ruby | codegraph-python
echo "codegraph: ${CG:-missing} · extractor: ${EX:-missing}"
```

| Insights side-car | `codegraph` + the language's extractor | Do |
|---|---|---|
| found | `codegraph` found | Check it against the code as it is now (§1.6), then lower it (§1.7) |
| found | `codegraph` missing | It cannot be lowered here. Use its records as an inventory only (§2), read the code, and tell the user that `codegraph domain` would give the starting model |
| missing | both found | Propose the run: prepare what is free (§1.3), **show the cost and ask** (§1.4), run on a yes (§1.5) |
| missing | one is missing | Tell the user in one line that `codegraph explain` would give an explained inventory of this code and that it is not installed here (`brew install --cask defsquare/tap/codegraph`, then `defsquare/tap/codegraph-<language>`), and continue with the manual workflow. Never guess a path; never install anything |

### 1.1 An existing result comes first

Take also a path the user names. A side-car that is found is used where it
lies, on any language, with or without the CLI: reading it needs `jq` alone.
Its first and last lines say what it explains:

```bash
I=specy/codegraph/model.insights.jsonl                # the side-car found
head -n 1 "$I" | jq '{kind, promptVersion, metamodel, models, provider, depth, langs: .source.langs}'
tail -n 1 "$I" | jq '{counts, generatedAt}'
```

- `kind` is `codegraph.insights/2` or `codegraph.insights/1`, and
  `source.langs` holds the language of this corpus. Otherwise it is not this
  project's result: say so, and treat the insights as missing.
- A `/1` file holds records of explain's earlier prompts only, and so does a
  `/2` file whose records carry no `"prompt": "3"`: the lowering reads none of
  them (§1.7). Bringing them to the current prompt is a new paid run (§1.4).
- `domain-facts.json` beside it is the facts dossier. Missing with the CLI
  there: build it (§1.3, no model call).
- An existing result is not paid for again: a run with the same models reuses
  every record that still matches the code (§1.6).

### 1.2 The tools and the provider

`CG` and `EX` come from the lookup above. A Java corpus with only the jar
(`CODEGRAPH_JAR`, or `$CODEGRAPH_HOME/extractors/java/target/codegraph-java.jar`)
runs it as `java -jar "$JAR"` in place of `"$EX"`.

The provider a run would use. Name it in every `explain` command below, so the
estimate you show is the estimate of the run that follows:

```bash
if   [ -n "${OPENROUTER_API_KEY:-}" ]; then P=openrouter
elif [ -n "${CLOUDFLARE_API_TOKEN:-}" ] && [ -n "${CLOUDFLARE_ACCOUNT_ID:-}" ]; then P=cloudflare      # Cloudflare AI Gateway
elif command -v claude >/dev/null; then P=claude-code                                                # the local Claude Code, headless, no key
else P=; fi
```

Test that a variable is set; never print its value. With `P` empty the free
steps still work (drop `--provider`), a run cannot: tell the user which
variable to set, or that `--provider claude-code` needs the `claude` CLI.

### 1.3 What costs nothing: the model, the facts, the estimate

All artifacts go to `specy/codegraph/` (create it; add it to `.gitignore` or
commit it — the insights are worth keeping, the `model.db` cache is not):

```bash
mkdir -p specy/codegraph
M=specy/codegraph/model.jsonl
SRC=src/main/java                              # ONE source root (src/ on a TypeScript project); several modules → run once per root, one model each
"$EX" --src "$SRC" --out "$M"
"$CG" validate "$M"                             # exit 3 = findings; the artifacts are still usable, note it
"$CG" domain-facts "$M" --out specy/codegraph/domain-facts.json            # add --framework spring on Spring/Jakarta code
"$CG" explain "$M" --src "$SRC" --provider "$P" --estimate --json > specy/codegraph/explain-estimate.json
"$CG" explain "$M" --src "$SRC" --provider "$P" --dry-run > specy/codegraph/explain-plan.txt     # every unit, its layer and its status
```

The estimate (`kind: codegraph.explainEstimate/1`) gives `units`, `calls`,
`promptTokens`, `completionTokens`, the same per level (`byLevel.operation |
type | module`), `byStatus` (`llm` to be called, `template` described without
a call, `reuse` already explained) and `models.leaf` / `models.rollup`. It
holds tokens, not money: a cost needs the two prices, in USD per million
tokens.

**A price is read or given, never remembered.** Say where each one came from.

```bash
MODEL=$(jq -r '.models.leaf' specy/codegraph/explain-estimate.json)
# openrouter: the public model list gives USD per token; IN and OUT are USD per million
read -r IN OUT < <(curl -s https://openrouter.ai/api/v1/models | jq -r --arg m "$MODEL" \
  '.data[] | select(.id == $m) | .pricing | "\(.prompt | tonumber * 1e8 | round / 100) \(.completion | tonumber * 1e8 | round / 100)"')
"$CG" explain "$M" --src "$SRC" --provider "$P" --estimate --price-in "$IN" --price-out "$OUT" --json > specy/codegraph/explain-estimate.json    # adds priceIn, priceOut, cost
```

- `cloudflare` takes the same `author/model` names: the same list price is an
  approximation of its bill, and is shown as one.
- `claude-code` is billed by the user's Claude plan, not per call: show the
  calls and the tokens (its estimate counts what Claude Code adds to every
  prompt), say that they count against the plan's limits, and add a list-price
  figure only with prices read from Anthropic's pricing page or given by the
  user.
- Two models (`models.rollup` differs from `models.leaf`): price `byLevel`
  yourself — operations at the leaf prices, types and modules at the rollup
  prices.
- No price can be read (no network, a model the list does not have): show the
  tokens, say the price is unknown, and ask the user for the two prices or for
  a decision on the volume alone.

### 1.4 Show the cost, then ask

Before any model call, show this, filled from the estimate:

```
## codegraph explain: what a run would cost
Scope: {SRC}: {units} units ({operation} operations, {type} types, {module} modules)
Model calls: {calls} ({template} described without a call, {reuse} already explained and reused)
Tokens: ~{promptTokens} in, ~{completionTokens} out
Served by: {provider}, {leaf model}{, {rollup model} for types and modules}. The source of each unit is sent there.
Estimated cost: ~${cost} at ${priceIn}/M in and ${priceOut}/M out ({where the prices were read}, {date})
              | your Claude plan: {calls} headless calls{, ~${cost} at list price}
              | unknown: no price found for {model}
Not counted: repair re-asks, rate-limit retries.
Duration: not estimated by the tool. One measured run made 1 800 calls in 50 minutes (OpenRouter, 4 in flight).
Cheaper: {a narrower scope}: {calls} calls, ~${cost}
```

Then ask one question: run it on everything, run it on the narrower scope, or
continue without it.

- **A narrower scope** is the modules where the domain lives, tests left out
  (this skill reads the tests itself, Phase 2 step 20). `--scope` takes module
  or type ids exactly as the model renders them; estimate that scope too, so
  the question carries both figures:
  ```bash
  SCOPE=$(jq -r '[.modules[] | select(.name | startswith("domain/")) | select(.name | test("\\.(test|spec)\\.") | not) | .id] | join(",")' specy/codegraph/domain-facts.json)   # the prefix: a folder (TypeScript, one module per file) or a package (com.acme.order)
  "$CG" explain "$M" --src "$SRC" --provider "$P" --scope "$SCOPE" --estimate --price-in "$IN" --price-out "$OUT" --json
  ```
  Units outside the scope get no record: they are read by hand.
- **Wait for the answer.** Only an explicit yes starts a run, and it covers the
  scope and the estimate that were shown: a wider scope, another provider or
  model, or a later run that plans new calls is a new question.
- **Nobody to ask** (an unattended run, an instruction to ask no question):
  the answer is no. Keep the block in `gaps.report` as what the run would have
  cost.
- **On a no**: no model call. Continue with `domain-facts.json` alone (it was
  free), and read the code for everything a fact does not settle.
- `--yes` is what lets the command spend without a terminal, so it stands for
  the user's consent: pass it only after that yes, never before.

Whole-repository corpora are large (a 250 k-entity monolith plans ~100 M
prompt tokens): there, propose a scope per candidate context, never the whole.

### 1.5 The run, and what it really cost

```bash
"$CG" explain "$M" --src "$SRC" --provider "$P" [--scope "$SCOPE"] --out specy/codegraph/model.insights.jsonl --yes
"$CG" insights "$M" --runs           # the ledger: calls, tokens and cost of each run
"$CG" insights "$M" --failures       # the units left without a record, each with its reason
```

- It is long. Start it in the background and tell the user it is running. An
  interrupted run loses nothing: the same command resumes, finished units are
  reused.
- When it ends, say what it cost beside what was announced: `Explained {llm}
  units in {calls} calls for ${cost} (estimate ~${estimate})`.
- A failed unit is reported, not hidden. `--retry-failed` redoes the failed
  units once when the reason is transient (a timeout, a rate limit); an
  account problem (401, 402) goes to the user.
- `--max-calls N` runs a dependency-consistent prefix (leaves first): a way to
  try the pipeline, not a useful subset for extraction. Everything already
  explained is **reused** by a later run, not paid twice.
- `--concurrency 1` for a fresh OpenRouter account (20 requests a minute); the
  client backs off on a 429 and resumes, but a lower concurrency wastes less.
- `--framework spring` on `domain-facts` adds stereotypes (`controller`,
  `service`, `repository`, `entity`…) and `entryPoint` flags to the facts.
- Then lower the result (§1.7).

### 1.6 Is an existing result still current?

A record carries the fingerprint of what it explained: its source, its facts
and the fingerprints of what it depends on. So the plan of a run tells which
records still match the code. Ask for the plan of **the model that lies beside
the side-car**, against the source as it is now. Nothing is extracted, no
call is made and the side-car is left as it is: `--out "$I"` only says which
side-car to compare with. Keep the three options that name the models
the side-car was written with; with another model every unit looks changed.

```bash
M0="${I%.insights.jsonl}.jsonl"                    # the model the side-car was written from
"$CG" explain "$M0" --src "$SRC" --out "$I" \
     --model "$(head -n 1 "$I" | jq -r .models.leaf)" --rollup-model "$(head -n 1 "$I" | jq -r .models.rollup)" --depth "$(head -n 1 "$I" | jq -r .depth)" \
     --estimate --json | jq '{units, calls, reuse: .byStatus.reuse}'
# that model does not know the files added since: list them
git log --since="$(tail -n 1 "$I" | jq -r .generatedAt)" --diff-filter=A --name-only --format= -- "$SRC" | sort -u
```

- `calls: 0` and no file added: the insights are current. Use them.
- `calls: N`: the source of N units changed since. A changed type takes the
  units that depend on it along, so one edited line can mean a few hundred.
  Their records are stale; the same command with `--dry-run` in place of
  `--estimate --json` lists them, on the lines starting with `llm`.
- A file added since has no record at all.
- The stale and the missing are read by hand, or the side-car is brought up to
  date (below). Say in the summary which it was, with the two counts.

**Bringing the side-car up to date** is a run like any other: show its cost
and ask (§1.4). It needs a fresh model, made the way the old one was:

```bash
NOW="${I%.insights.jsonl}.now.jsonl"               # beside the old model, never over it
"$EX" --src "$SRC" --out "$NOW"
# an old model that went through the codegraph-metrics pass carries "cognitive" measures: without the same pass every unit looks changed
grep -q '"cognitive"' "$M0" && "$(tool codegraph-metrics)" "$NOW" --src "$SRC"
"$CG" explain "$NOW" --src "$SRC" --out "$I" --model … --rollup-model … --depth … --estimate --json | jq '{units, calls, reuse: .byStatus.reuse}'
```

- The estimate plans about what the check above found: show that cost and
  ask. On a yes the run is the command of §1.5 on `$NOW`, with `--out "$I"`
  and the same three options; `$NOW` then replaces the old model.
- The estimate plans most of `units` although the check found few changes:
  the fresh model was not made the way the old one was (the metrics pass, an
  option or a version of the extractor), and its fingerprints say nothing
  about the code. Never propose to pay for everything again on that ground:
  stay with the insights as they are.
- No provider configured here serves the side-car's model: an update would
  explain everything again with another one. The question says so.

Without the CLI, or without the model beside the side-car, the fingerprints
cannot be checked. Compare the side-car's `generatedAt` with the history of
the source root, read by hand the records of the files changed since, and say
in the summary that the insights were not checked against the code:

```bash
git log --since="$(tail -n 1 "$I" | jq -r .generatedAt)" --name-only --format= -- "$SRC" | sort -u
```

### 1.7 Lowering: the starting model, free

`codegraph domain` reads the model and explain's store `<model>.insights.db`
beside it (read-only) and writes the domain model. No model call, no source
read, a few seconds:

```bash
D=specy/codegraph/model.domain
[ -f "${M%.jsonl}.insights.db" ] || "$CG" explain "$M" --import "$I" --yes    # a side-car with no store beside its model: rebuild the store from it, no call
"$CG" domain "$M" --out "$D" 2> specy/codegraph/model.domain-summary.txt
"$CG" domain "$M" --boundaries "$B" --out "$D" 2> specy/codegraph/model.domain-summary.txt   # with a codegraph.boundaries/1 file: its entry points imply commands and queries
```

- `--import` replaces the records of an existing store: run it only when no
  store lies beside the model, as above.
- No store and no side-car: the command stops (exit 2). Explain has not run;
  the question is §1.4's.
- A `note:` on stderr that records of an earlier prompt were skipped: those
  units have no reading in the file, and it holds their facts alone. Say so;
  a new explain run is §1.4's question.
- `--contexts FILE` splits the modules into the bounded contexts of a
  `codegraph.contexts/1` file the user keeps; `codegraph domain contexts`
  proposes one in one **paid** call: `heuristics/codegraph-lowered.md` §5.

Then read `heuristics/codegraph-lowered.md`: the file is where the extraction
starts.

---

## 2. Reading the artifacts

### `domain-facts.json` (`kind: codegraph.domainFacts/1`)

```
types[]      { id, kind (Java: class|interface|enum|record|annotation; TypeScript: class|interface|typeAlias; each language has its own), name, module, anchor{file,span}, stereotype? (with --framework),
               annotations[{name, arguments[{name, value}]}], supertypes[{name, relation, external}],
               fields[{name, declaredTypeName, declaredTypeKind, declaredTypeExternal, value?, annotations[], anchor}],
               operations[{id, kind (method|constructor), name, signature, anchor, entryPoint, annotations[], metrics{sloc,cyclomatic},
                           invocations[{to, targetTypeName, targetStereotype, external, anchor}],
                           accesses[{field, ownerTypeName, isRead, isWrite, external, anchor}],
                           throws[{name, external, anchor}]}],
               injectionPoints[{id, declaredType, candidates[]}] }
modules[]    { id, name, types[], imports[{name, count, external}] }
```

Useful reads (all deterministic, sorted):

```bash
jq -r '.types[] | "\(.kind)\t\(.stereotype // "-")\t\(.name)\t\(.anchor.file)"' specy/codegraph/domain-facts.json
jq -r '.types[] | select(.name=="Order") | .fields[] | "\(.name): \(.declaredTypeName // "?") [\(.declaredTypeKind // "-")] \(.annotations|map(.name)|join(" "))"' specy/codegraph/domain-facts.json
jq -r '.types[] | .operations[] | select(.throws|length>0) | "\(.id) throws \(.throws|map(.name)|join(","))  @\(.anchor.file):\(.anchor.span[0])"' specy/codegraph/domain-facts.json
jq -r '.types[] | .operations[] | select(.entryPoint) | .id' specy/codegraph/domain-facts.json
jq -r '.modules[] | "\(.name) -> \(.imports|map(select(.external|not)|.name)|join(", "))"' specy/codegraph/domain-facts.json
```

### `model.insights.jsonl` (`kind: codegraph.insights/2`, or `/1` before explain's prompt 3)

One JSON per line: a `header`, then `i` records sorted operations → types →
modules, then an `eof` with counts and usage. Every record:

```
{ t:"i", id, key{lang,module,symbol}, level: operation|type|module|directory, kind, name, file, scc?[members],
  origin: llm|template, prompt?, block{…}, fingerprint, model, usage }
```

- `prompt: "3"` marks a record of explain's current prompt: only those are
  lowered. Records without it are of an earlier prompt.
- `origin: template` = a trivial accessor/contract described without a model
  call (getter, setter, equals/hashCode/toString, field-assigning constructor).
  Never an operation in the `.domain`: its field is already in the type.
- `scc` = the record belongs to a dependency cycle; every member lists the
  whole group. At module level this is **mutually dependent packages**.
- `block.confidence` ∈ [0,1] is the model's own estimate.

The blocks are explain's answers, and their shape is explain's to change:
**`codegraph domain` maps them onto the grammar, not you** (§3). Read a
record to see what one answer said about one unit, its words and its
confidence, when a `claimed` element or a finding of the lowered file needs
it:

```bash
"$CG" insights "$M" --id '<entity id>'                 # one record whole: the block field by field, what the checks removed on receipt
```

Reads that hold for every prompt's records:

```bash
I=specy/codegraph/model.insights.jsonl
jq -r 'select(.t=="i" and .level=="type") | "\(.block.confidence)\t\(.block.concept)\t\(.name)\t\(.file)"' $I | sort -k2      # the inventory, when nothing can be lowered
jq -r 'select(.t=="i" and .block.confidence < 0.5) | "\(.level)\t\(.block.confidence)\t\(.id)"' $I      # what to read by hand
jq -c 'select(.t=="i" and .level=="module") | {name, ctx: .block.boundedContextHint, kernel: .block.sharedKernelHint, cycle: .scc}' $I
jq -r 'select(.t=="i" and .level=="module") | .block.glossary[]? | select(.concern=="domain") | "\(.word)\t\(.sense)\t\(.meaning)"' $I | sort -u   # the domain words and what they mean
jq -c 'select(.t=="i" and .level=="module") | {name, words: [.block.glossary[]? | select(.polysemous) | {word, senses}]} | select(.words|length>0)' $I   # words used in two senses
jq -r 'select(.t=="eof") | .counts, .usage' $I
```

On a module-per-file language (TypeScript, Python) a `module` record is one
file: the bounded-context hints of the files of one folder are read together.

---

## 3. From explain's answers to constructs: codegraph's job

There is no table here to apply by hand. `codegraph domain` joins each answer
with the facts, keeps the references that pass its checks, says on every line
what it rests on, and writes a finding where it could not join. Start from
its output (§1.7, `heuristics/codegraph-lowered.md`). When it cannot run (no
CLI), the records are an inventory and a hint only (§4); the construct of
each element is decided by the Decision Tests on the code.

What the lowering does not carry and the module records still give:

| Module record | Use |
|---|---|
| `ubiquitousLanguage[]`, `glossary[]` entries of `concern: domain` | the `:: "description"` texts you write or correct, and the glossary in `gaps.report` |
| a `glossary[]` entry with `polysemous: true`, or one word two modules define differently | a `gaps.report` note: the word names two concepts. Inside one context, a candidate rename; across two, evidence of a context boundary (to confirm) |
| `boundedContextHint` | a candidate context (Phase 1 step 6); `codegraph domain contexts` puts these hints in front of a model to propose a contexts file, a paid call (`heuristics/codegraph-lowered.md` §5) |
| `scc` + `sharedKernelHint` | context-map `SharedKernel` when the packages are one context; otherwise a **refactoring note** "package cycle" naming the members and the hint |
| `words[]` of `concern: technical` making up a whole name | a hint for Test 2 that the element is not domain; apply the test yourself |

---

## 4. Evidence rules (how the Decision Tests read the artifacts)

- **A lowered file.** Its basis words decide: `declared` and `derived` are
  facts, `claimed` is an answer to confirm, `said` is a person's
  (`heuristics/codegraph-lowered.md` §2). A `claimed` element passed
  codegraph's reference checks, which makes it a well-formed reading, not a
  true one.
- **Test 1 — real?** A domain-facts entry (a field, an annotation, a call, a
  throw site, an import) is production evidence. A record read on its own
  (no lowering) **is not**: it must point at a fact, the record's
  `file`/span and a matching domain-facts entry, or be confirmed by reading
  that span. A record with no confirming fact is treated like test-only
  evidence at best (`// NOTE: inferred by codegraph explain, unconfirmed`),
  or dropped.
- **Confidence.** `confidence ≥ 0.7` with a confirming fact → emit. `0.4 – 0.7`
  → open the anchored span before emitting. `< 0.4` → `// UNCLEAR` or read the
  source as in the manual workflow. Never let a confidence number replace a
  fact. In a lowered file, a concept below the threshold already carries
  `candidate-concept`.
- **Test 2 — domain?** `concept: notDomain` and `stereotype` = infrastructure
  glue are strong hints to omit, but apply the test yourself; the model is a
  colleague, not an oracle.
- **Test 3 — faithful?** A predicate an answer wrote is prose, never grammar:
  the lowered file prints it `opaque "…"`. Rewrite it against the guard
  clause it is anchored on (`heuristics/codegraph-lowered.md` §3); if the
  grammar cannot say it, `// UNCLEAR` as usual.
- **Test 4 — right construct?** A `claimed` kind is a proposal. Run the
  construct table on it; a `value` with an `@Id` field in domain-facts is an
  entity, whatever the answer says (the lowering writes `candidate-concept`
  there), and an `aggregate` that owns no child entity stays an aggregate
  (without `entities { }`) only when the code treats it as the unit of
  consistency: a repository of its own, invariants guarded on every change.
- **Names.** The lowered file and the records keep the code's names (quoted
  `@"…"` where the bare spelling is not legal): copy them. Where the model's
  name has to differ, the code's name goes beside it (`// source-name:`, main
  skill, Output Conventions).
- **Tests still count.** Test-aware enrichment (Phase 2, step 20) is unchanged:
  read the test suites yourself. Where test files sit under the source root
  their records exist (most are `notDomain`); they do not replace that reading.
- **Facts without insights** (the run was declined). Walk the `types[]` of
  `domain-facts.json`: fields, annotations, calls and throw sites are facts,
  and the construct of each type is decided by the Decision Tests alone, with
  the span open whenever a fact does not settle it.
- **Source comments.** A lowered element keeps its anchor
  (`// source: path:start-end <basis>`). Elsewhere `// source:` uses the
  record's `file` (root-relative under `--src`), with `:L<start>` from the
  domain-facts anchor when the construct comes from one span.

---

## 5. Incremental updates

Every insights record carries a `fingerprint`: a hash of the unit's source,
its facts and its dependencies' fingerprints. On the next run:

1. Re-extract the model, rebuild `domain-facts.json`, and estimate (§1.6):
   unchanged units are reused for free, the changed ones are new model calls.
   With `calls: 0` nothing is spent and nothing is asked. Otherwise show the
   cost of the update and ask (§1.4), then rerun `codegraph explain`. Without
   a yes, the units the plan lists as `llm` are re-extracted by reading their
   source.
2. Lower again (§1.7) and diff the new lowering against the one the model was
   started from (`heuristics/codegraph-lowered.md` §7): a line added, changed
   or removed is a definition to revisit.
3. Proceed as in Incremental Update Mode with that set, unioned with the VCS
   delta.
