# Codegraph-assisted extraction

Load this file when the project already holds codegraph artifacts (a
`*.insights.jsonl` side-car, a `domain-facts.json`), **or** when the `codegraph`
CLI is reachable and the corpus is in a language it extracts (Java, C#,
TypeScript, Elixir, Ruby). Codegraph turns the codebase into two
machine-readable artifacts you read **instead of** opening every class:

| Artifact | What it is | Evidence weight |
|---|---|---|
| `domain-facts.json` | One dossier per corpus type: fields with declared types, annotations with their written arguments, every operation's calls / field accesses / throw sites, supertypes, framework stereotypes and DI wiring, module imports. A **join of facts the extractor declared** — nothing interpreted. | **Production code** (Decision Test 1: yes) |
| `model.insights.jsonl` | One record per operation, type and module, produced by an LLM that walked the graph bottom-up: a prose `description` plus a structured block **in the Specy vocabulary** (concept, owner, safe/idempotent, handled command, emitted events, preconditions, invariants, SPIs, state machine, APIs/SPIs of a module…). | **Inference** — accept only with a confirming fact (see "Evidence rules") |

The source tree stays the last word: every record carries the file and the
span it was explained from, so a doubtful claim is one `sed -n` away.

The insights are what `codegraph explain` wrote. That command calls a model
once per operation, type and module: it is **the one step here that costs money
and sends source code to a provider**. Everything else in §1 runs on this
machine and costs nothing.

---

## 1. Finding the insights, or producing them

A **discovery workspace** comes first: when `.codegraph/discovery.json` exists
at the repository root, read `heuristics/codegraph-workspace.md`. Its models,
side-cars and dossiers are read where they lie, in `.codegraph/`, then
`specy/codegraph/`, then any `*.insights.jsonl`; nothing below is run again,
and the cost question it answered is not asked twice.

Start with these two checks, both of them, before concluding anything:

```bash
# 1. an existing result
ls specy/codegraph/*.insights.jsonl 2>/dev/null
find . -name '*.insights.jsonl' -not -path '*/node_modules/*' -not -path './.git/*' 2>/dev/null
# 2. the tools: $CODEGRAPH_HOME/bin first, then the PATH. `which codegraph` alone is not the test
tool() { local t="${CODEGRAPH_HOME:+$CODEGRAPH_HOME/bin/$1}"; if [ -n "$t" ] && [ -x "$t" ]; then echo "$t"; else command -v "$1" || true; fi; }
CG=$(tool codegraph)
EX=$(tool codegraph-typescript)      # the extractor of the corpus: codegraph-java | codegraph-csharp | codegraph-typescript | codegraph-elixir | codegraph-ruby
echo "codegraph: ${CG:-missing} · extractor: ${EX:-missing}"
```

| Insights side-car | `codegraph` + the language's extractor | Do |
|---|---|---|
| found | either | Use it (§1.1). With the `codegraph` CLI, check it against the code as it is now (§1.6) |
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

- `kind` is `codegraph.insights/1` and `source.langs` holds the language of
  this corpus. Otherwise it is not this project's result: say so, and treat
  the insights as missing.
- `domain-facts.json` beside it is the facts dossier. Missing with the CLI
  there: build it (§1.3, no model call). Missing without the CLI: the insights
  still serve, each block confirmed by reading its span (§4).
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

### `model.insights.jsonl` (`kind: codegraph.insights/1`, `metamodel: specy.domain/3`)

One JSON per line: a `header`, then `i` records sorted operations → types →
modules, then an `eof` with counts and usage. Every record:

```
{ t:"i", id, key{lang,module,symbol}, level: operation|type|module, kind, name, file, scc?[members],
  origin: llm|template, block{…}, fingerprint, model, usage }
```

- `origin: template` = a trivial accessor/contract described without a model
  call (getter, setter, equals/hashCode/toString, field-assigning constructor).
  Never an operation in the `.domain` — its field is already in the type.
- `scc` = the record belongs to a dependency cycle; every member lists the
  whole group. At module level this is **mutually dependent packages**.
- `block.confidence` ∈ [0,1] is the model's own estimate.

Blocks, by level (the field names ARE the metamodel's):

| Level | Block fields |
|---|---|
| operation | `name`, `description`, `safe`, `idempotent`, `owner` (entity\|aggregate\|domainService\|applicationService\|infrastructureService\|repository\|valueType\|unknown), `handlesCommand`, `emits[{name, kind: internal\|external\|error\|temporal}]`, `preconditions[{name, predicate, violationReason}]`, `postconditions[{name, predicate}]`, `invariantsEnforced[]`, `usesSpi[{name, capability}]`, `domainTerms[]`, `confidence` |
| type | `name`, `description`, `concept` (entity\|readOnlyEntity\|aggregate\|valueType\|enum\|repository\|domainService\|applicationService\|infrastructureService\|event\|command\|query\|interface\|stateMachine\|invariant\|…\|notDomain\|unknown), `eventKind`, `interfaceRole` (API\|SPI), `aggregateRoot`, `containedIn`, `syncPattern`, `identity`, `fields[{name, type, kind: primitive\|valueType\|entityReference\|enum\|collection}]`, `invariants[{name, predicate, enforcement}]`, `stateMachine{states[], transitions[{from,to,operation}]}`, `relatesTo[{name, concept}]`, `exposes[]`, `dependsOn[{name, role}]`, `domainTerms[]`, `confidence` |
| module | `name`, `description`, `apis[{name, operations[]}]`, `spis[{name, capability}]`, `dependsOn[]`, `concepts[{name, concept}]`, `boundedContextHint{name, rationale}`, `sharedKernelHint`, `ubiquitousLanguage[{term, definition}]`, `glossary[{word, concern, sense, meaning, polysemous, senses[{in, sense}]}]`, `confidence` |

Every block also carries `words[{word, in[], concern: domain|technical|ambiguous,
sense, meaning, confidence}]`: the words its names are made of, each with what
it means there. A module's `glossary[]` reconciles the words of its types;
`polysemous: true` marks a word its types use in more than one sense.

On a module-per-file language (TypeScript) a `module` record is one file: the
bounded-context hints of the files of one folder are read together.

Useful reads:

```bash
I=specy/codegraph/model.insights.jsonl
jq -r 'select(.t=="i" and .level=="type") | "\(.block.confidence)\t\(.block.concept)\t\(.name)\t\(.file)"' $I | sort -k2
jq -c 'select(.t=="i" and .level=="type" and .block.concept=="entity") | {name, identity: .block.identity, fields: .block.fields, invariants: .block.invariants, sm: .block.stateMachine}' $I
jq -c 'select(.t=="i" and .level=="operation" and .origin=="llm") | {id, safe: .block.safe, owner: .block.owner, cmd: .block.handlesCommand, pre: .block.preconditions, emits: .block.emits, spi: .block.usesSpi, c: .block.confidence}' $I
jq -c 'select(.t=="i" and .level=="module") | {name, ctx: .block.boundedContextHint, apis: .block.apis, spis: .block.spis, deps: .block.dependsOn, ul: .block.ubiquitousLanguage, cycle: .scc}' $I
jq -r 'select(.t=="i" and .block.confidence < 0.5) | "\(.level)\t\(.block.confidence)\t\(.id)"' $I      # what to read by hand
jq -r 'select(.t=="i" and .level=="module") | .block.glossary[]? | select(.concern=="domain") | "\(.word)\t\(.sense)\t\(.meaning)"' $I | sort -u   # the domain words and what they mean
jq -c 'select(.t=="i" and .level=="module") | {name, words: [.block.glossary[]? | select(.polysemous) | {word, senses}]} | select(.words|length>0)' $I   # words used in two senses
jq -r 'select(.t=="eof") | .counts, .usage' $I
```

---

## 3. From insights to Specy constructs

Insights are already in the metamodel's words; the mapping is mostly a copy,
under the evidence rules of §4.

| Insights | `.domain` construct |
|---|---|
| type `concept: entity` (+ `identity`) | `entity Name { identity … fields { … } }` — fields from **domain-facts** (declared types, constraints from annotations), the block's `fields[].kind` deciding primitive / value / reference / enum |
| type `concept: aggregate`, `aggregateRoot: true`; other types with `containedIn: Name` | `aggregate Name { … entities { Child … } }` — children = types of `concept: entity` whose `containedIn` names it (confirm with a `@OneToMany(cascade…)` / composition fact). **With no such child it is an `entity`**, whatever `concept` and `aggregateRoot` say: a root alone keeps no invariant between entities. `containedIn` sometimes holds a package or a file path instead of a type: only a value naming a type counts |
| type `concept: readOnlyEntity`, `syncPattern` | `read-only entity … sourced-from … synced-via …` |
| type `concept: valueType` | `value Name { fields { … } }` |
| type `concept: enum` | `enum Name { camelCase values }` — values from domain-facts `fields[].value` |
| type `concept: command` / `query` | `command` (with `identity` = correlation id) / `query` (`reads-from`, `returns`) |
| type `concept: event`, `eventKind` | `event` / `external event` / `error event` / `temporal event` — `fields { }` from domain-facts |
| type `concept: domainService` / `applicationService` / `infrastructureService` | the matching service block; infrastructure = signatures only + `spi interface` |
| type `concept: repository` | derived from its entity — do NOT hand-author; use it to confirm the entity's persistence |
| type `concept: interface`, `interfaceRole` | `api interface` (`exposes …`) / `spi interface` (`describes …`) |
| type `invariants[]` (+ `enforcement`) | `invariants { name :: "…" { predicate } enforcement … }` inside the type |
| type `stateMachine` | `states { machine Name { state …  final …  a --> b on <operation> } }` — the enum-typed status field in domain-facts is the fact behind it |
| type `relatesTo[]` | `references { }` with cardinality from the declared field type (`List<T>` → `1..N`) |
| type `exposes[]` / `dependsOn[{role:API}]` | the module's `api interface` / `depends on` |
| type `dependsOn[{role:SPI}]`, operation `usesSpi[]` | an `spi interface` + the `infrastructure service` it `describes` |
| operation `handlesCommand` | `"Label" on CommandType { … }` inside the owner (the label is the operation's `name`) |
| operation `safe` / `idempotent` | `safe` / `unsafe` / `idempotent` on the operation |
| operation `preconditions[]` | `precondition name :: "…" { predicate } rejects "violationReason"` — the predicate must be re-expressed in the grammar (Test 3); the domain-facts **throw site** is the fact |
| operation `postconditions[]` | `postcondition name :: "…" { predicate }` |
| operation `emits[]` | `emits Event` (kind `error` → an `error event`); the fact is a `publish`/`throw` call in domain-facts |
| operation `invariantsEnforced[]` | cross-check against the type's `invariants[]`; an invariant named here but absent there → add it to the type |
| type `concept: notDomain` / operation `owner: unknown` | omit (`// NOTE: … (infrastructure)`) unless a fact contradicts |
| module `boundedContextHint` | a `context Name (shortname)` candidate — one `.domain` per context; confirm with the module import graph (few imports across the hint = a boundary) |
| module `boundedContextHint` clusters, module `spis[]` wrapping a vendor product | a candidate `subdomain` per cluster of hints sharing a vocabulary, and a candidate `generic` one per context that mostly adapts a third-party product — classification always under `// NOTE: classification to confirm — {evidence}` (main skill, Phase 1 step 6) |
| module `apis` / `spis` / `dependsOn` | `module { exposes { } requires { } depends on { } }` |
| module `ubiquitousLanguage[]`, `glossary[]` entries of `concern: domain` | the `:: "description"` texts and the glossary in `gaps.report` |
| `glossary[]` entry with `polysemous: true`, or one word two modules define differently | a `gaps.report` note: the word names two concepts. Inside one context, a candidate rename; across two, evidence of a context boundary (to confirm) |
| `words[]` of `concern: technical` making up a whole name | a hint for Test 2 that the element is not domain; apply the test yourself |
| module `scc` + `sharedKernelHint` | context-map `shared kernel` when the packages are one context; otherwise a **refactoring note** "package cycle" naming the members and the hint |
| any record `description` | the construct's `:: "…"` description, shortened to one sentence |

---

## 4. Evidence rules (how the Decision Tests read the artifacts)

- **Test 1 — real?** A domain-facts entry (a field, an annotation, a call, a
  throw site, an import) is production evidence. An insights block **alone is
  not**: it must point at a fact — the record's `file`/span and a matching
  domain-facts entry — or be confirmed by reading that span. A block with no
  confirming fact is treated like test-only evidence at best (`// NOTE:
  inferred by codegraph explain, unconfirmed`), or dropped.
- **Confidence.** `confidence ≥ 0.7` with a confirming fact → emit. `0.4 – 0.7`
  → open the anchored span before emitting. `< 0.4` → `// UNCLEAR` or read the
  source as in the manual workflow. Never let a confidence number replace a fact.
- **Test 2 — domain?** `concept: notDomain`, `owner: unknown` on a templated
  accessor, `stereotype` = infrastructure glue are strong hints to omit — but
  apply the test yourself; the model is a colleague, not an oracle.
- **Test 3 — faithful?** Predicates in `preconditions[]` / `invariants[]` are
  prose or pseudo-code, never grammar. Rewrite them against the actual guard
  clause (domain-facts `throws[].anchor` points at it); if the grammar cannot
  say it, `// UNCLEAR` as usual.
- **Test 4 — right construct?** The `concept` is a proposal. Run the construct
  table on it; a `valueType` with an `@Id` field in domain-facts is an entity,
  whatever the block says, and an `aggregate` that owns no child entity stays an
  aggregate (without `entities { }`) only when the code treats it as the unit
  of consistency: a repository of its own, invariants guarded on every change.
- **Names.** `fields[].name` and the record's `name` are the code's names: copy
  them. Where the model's name has to differ, the code's name goes beside it
  (`// source-name:`, main skill, Output Conventions).
- **Tests still count.** Test-aware enrichment (Phase 2, step 20) is unchanged:
  read the test suites yourself. Where test files sit under the source root
  their records exist (most are `notDomain`); they do not replace that reading.
- **Facts without insights** (the run was declined). Walk the `types[]` of
  `domain-facts.json` in place of the insights records: fields, annotations,
  calls and throw sites are facts, and the construct of each type is decided by
  the Decision Tests alone, with the span open whenever a fact does not settle
  it.
- **Source comments.** `// source:` uses the record's `file` (root-relative
  under `--src`); add `:L<start>` from the domain-facts anchor when the
  construct comes from one span.

---

## 5. Incremental updates by fingerprint

Every insights record carries a `fingerprint` — a hash of the unit's source,
its facts and its dependencies' fingerprints. Store the map `id → fingerprint`
in `specy/.meta.json` (see the Meta File section). On the next run:

1. Re-extract the model, rebuild `domain-facts.json`, and estimate (§1.6):
   unchanged units are reused for free, the changed ones are new model calls.
   With `calls: 0` nothing is spent and nothing is asked. Otherwise show the
   cost of the update and ask (§1.4), then rerun `codegraph explain`. Without
   a yes, the units the plan lists as `llm` are the delta, re-extracted by
   reading their source.
2. Diff fingerprints: changed / new / vanished record ids → the definitions to
   re-extract (the filemap maps ids to Specy definitions through `file`).
3. Proceed as in Incremental Update Mode with that set; `git diff` is no longer
   the only delta source and catches nothing the fingerprints miss.
