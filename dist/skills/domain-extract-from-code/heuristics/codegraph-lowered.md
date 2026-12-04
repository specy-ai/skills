# Starting from a lowered `.domain`

Load this file when a **lowered domain model** is at hand:

- a codegraph discovery workspace names one: `steps.domain.findings.model` in
  `.codegraph/discovery.json`, the file `.codegraph/<root>.domain`
  (`heuristics/codegraph-workspace.md`);
- the user gives a `.domain` file whose context says `observed`
  (`context Name observed {`), or one is found in the project whose first
  line reads `// A domain model lowered by codegraph`;
- `heuristics/codegraph.md` §1 produced one in `specy/codegraph/`.

A working copy of an earlier run (its first line reads `// Started from
codegraph's lowered model`, §1) is no new lowering: it is the existing model
of the update modes, and a new lowering is its delta (§7).

`codegraph domain` wrote it: the code model's facts joined with the answers of
`codegraph explain` that passed deterministic checks, printed at the
`observed` conformance level of the domain language. It ran no model and read
no source. It is the **starting point**: you tighten it into a `strict` model
with the domain expert; you do not re-extract what it holds, and you never
rebuild it from explain's records by hand.

---

## 1. Read it before you change it

1. **Never edit the lowered file.** It is codegraph's output, and the next
   lowering replaces it. Copy it twice: to `specy/{domain}.domain`, the file
   you work on, and unchanged to `specy/codegraph/lowered.domain`, the base
   the next update diffs against. Record its path and its `sha256sum` in
   `.meta.json` (§7). Read the header comments first (step 3), then, in the
   working copy only, replace them with one line:
   `// Started from codegraph's lowered model {path} (sha256 {first 12}), tightened with the domain expert.`
2. **Validate it** when the `specy` CLI is reachable (`command -v specy`):
   ```bash
   specy validate specy/{domain}.domain
   ```
   It prints one `[info]` line per **recomputable** finding (the ten codes
   of §4), then `domain (dsl) OK, N finding(s)`. The
   testimonies (§4) are not counted there: they are only in the file. An error
   means the file does not parse: say so and stop. A refusal of the word
   `observed` means the installed `specy` predates the observed level: say so,
   and go on without validation until it is updated. Without the CLI, say
   that the file was not validated.
3. **Read the header comments.** They say what the file prints beyond the
   strict grammar, whether a contexts file was given (`// contexts: …`), the
   confidence below which a concept is a `candidate-concept`, and what is not
   lowered at all.
4. **Read the summary** the command wrote on stderr. The discovery walk keeps
   it in `.codegraph/reports/<root>.domain-summary.txt`. It counts the
   elements by kind, the owners of the operations by rule, the findings by
   code, and every **not lowered — reason: N** line: what the lowering left
   out and why. Those lines are your list of what to look for in the code
   (§5). Its `note:` lines say when explain's records were of an earlier
   prompt or were asked without the boundaries file: those units have no
   reading in the file; a new `codegraph explain` run is a paid question for
   the user (`heuristics/codegraph.md` §1.4), never yours to start.

How the file is laid out:

```
module @"com.acme.order" :: "…" {
  // basis: declared
  // description: claimed
  aggregate Basket :: "…" {
    // source: com/acme/order/Basket.java:7-57 claimed
    // FINDING: no-identity: aggregate with no identity: none was answered and no field carries an identity annotation
    fields {
      total : long
        // source: com/acme/order/Basket.java:9-9 declared
    }
```

- `// source: path:start-end <basis>` follows each element and each clause:
  the evidence anchor, relative to the source root, then how it is known.
  `// basis: <basis>` stands where nothing anchors (a context, a Java
  package). `// description: claimed` says that a description is an answer
  on an element whose own basis is not `claimed`.
- `// FINDING: <code>: <text>` follows what it is about (§4).
- `@"…"` is a **quoted name**: the code's own name where the bare spelling is
  not legal (`@"Basket.Line"`, `@"com.acme.order"`, `@"reference"`). It is
  legal at both levels and is the same name as its bare spelling. Keep it.
- `opaque "…"` stands where the language wants a type or an expression and
  the lowering had none to write (§3).
- A comment that is none of these keeps what the grammar has no place for,
  such as `// safe idempotent, claimed: a signature holds no safety`.

---

## 2. Work by basis

The basis word says what to check, and who settles it.

| Basis | What it is | What you do |
|---|---|---|
| `declared` | a fact of the code model: a module, a field and its type, an enum and its values, an operation written in its type, an import | Do not ask about it. Correct it only by pointing at the code: open the anchor; if the code says otherwise, the lowering is stale (the code changed since the model was extracted) or wrong; say which, with the line |
| `derived` | computed from facts: a reference and its cardinality, an identity an annotation marks, an operation's owner from what it writes or takes and returns, a `depends on` folded from imports | Do not ask about it either. Check the rule when the result surprises you; the same correction rule as `declared` |
| `generated` | a fact of code a generator produced | As `declared` |
| `claimed` | a language model's answer whose references passed codegraph's checks: an element's kind (entity, aggregate, value, service…), a description, an answered identity, an aggregate's `entities`, `for`, `about`, `sourced-from`, `safe`/`unsafe`/`idempotent`, a precondition, an invariant, an `emits`, a state machine, an implied command, query or error event, a service formed by a module | **Confirm or correct it with the domain expert**, anchor shown. Never a fact on its own |
| `said` | a person's own file: the contexts file's contexts, subdomains and map patterns | The person's: change it only when they say so |

**Confirming the claimed.** Go element by element, aggregates and entities
first, then their invariants, the events, the preconditions, the state
machines, then the rest. For each, show the line of the `.domain`, its anchor
(`file:start-end`) and the few lines of code there, and ask one question: is
this right? Ask several together when they are independent.

- **Confirmed**: change the basis word to `said`: a person now states it.
- **Corrected**: rewrite it as the expert says, keep the anchor, basis `said`.
  A kind that changes (an entity that is a value, a service that is
  infrastructure) passes the Decision Tests again.
- **Rejected**: remove it; when it was not domain, leave
  `// NOTE: {what} (infrastructure)` as Decision Test 2 says.
- **Nobody to ask** (an unattended run): it stays `claimed`. List it in
  `gaps.report` under "to confirm with a domain expert".

What you write yourself from reading the code (an expression, a field, a
reaction) is `claimed` with its anchor: it is a reading, yours. What the
expert tells you is `said`.

---

## 3. Every `opaque "…"`

`opaque` is allowed under `observed` only. Each one is turned into the
language, or left with its reason.

**An opaque expression** is a precondition's or an invariant's predicate as
the answer worded it:
`precondition quantityNotNegative { opaque "the quantity is zero or more" } rejects "negative quantity"`.

1. Open the anchor: for a precondition the throw site or the guard line, for
   an invariant the first guard of the operations that enforce it.
2. Write the predicate the code checks in the expression language (Expression
   Rules), over the fields and parameters the element declares:
   `precondition quantityNotNegative { quantity >= 0 } rejects "negative quantity"`.
   Decision Test 3 applies: the expression states the code's condition, not
   the answer's words.
3. The language cannot say it: keep the `opaque` and add
   `// UNCLEAR: {the business rule} ({why the grammar cannot express it})`.
   The file then stays `observed`, and the UNCLEAR becomes a requirement as
   usual.

**An opaque type** is a type the type language has no word for, as the code
writes it:

| Opaque type | Usually becomes |
|---|---|
| a library type (`opaque "java.lang.StringBuilder"`, `opaque "java.lang.Runnable"`) | a primitive (Type Mapping), or the field or parameter is infrastructure: remove it with a `// NOTE` (Test 2) |
| a type of the code that was not lowered (`opaque "Invoice"`, `opaque "com.acme.order.Priceable"`) | a domain type: declare it (it passes the Decision Tests and its fields come from the code), or it is infrastructure |
| a union or a wrapper (`opaque "Order \| Order[]"`, `opaque "? extends Order"`) | the domain type it carries: `list<Order>`, `Order` |
| `opaque "?"`: the code writes no type | read the code that sets and uses it, and state the type |

A type you cannot state stays `opaque` with a `// NOTE: {why}`.

---

## 4. The findings, code by code

A finding is a question to resolve. **Recomputable** findings follow from the
text: `specy validate` reports them whether or not the file says so. They are
the metamodel's ten: `no-identity`, `no-source`, `no-entity`, `no-anchor`,
`no-value`, `no-repository`, `no-return`, `no-compensating-command`,
`no-provider` and `opaque`; the first nine are the clauses `strict` requires
and `observed` lets a context leave out.
**Testimonies** are codegraph's: only the file holds them. When a finding is
resolved, delete its `// FINDING:` line. A testimony that names refactoring
material is resolved by a note in `specy/refactoring.report`.

| Code | Kind | What it means | What to ask or do |
|---|---|---|---|
| `no-identity` | recomputable | an entity, aggregate, read-only entity or command declares no identity: none was answered and no field carries an identity annotation | Ask which field identifies it; show its fields and the code's persistence mapping or unique constraint. Write `identity field : Type` and take the field out of `fields`. An entity nothing identifies may be a `value` (Test 4). A command: its correlation id, usually the target's id among the entry point's parameters; none in the code → the finding stays |
| `no-source` | recomputable | a read-only entity states no `sourced-from`, or an external event no `from` | Ask which context or system owns the data; write `sourced-from`, `synced-via` and `projected-by` from the adapter that loads it. An external event: the context or system it comes from, which the listener's topic, queue or client names; write `from` |
| `no-entity` | recomputable | a repository or a read-only repository names no entity or aggregate (`for`); a module of functions answered a repository is one | Follow what its operations load and save to the aggregate or entity they persist, and write `for X` (`read-only repository` when X is a read-only entity). It persists no domain element, or several unrelated ones: it is no repository; make it an infrastructure service (signatures only), behind an spi interface when the domain calls it |
| `no-anchor` | recomputable | a temporal event has no anchor (`reference … offset`, `instant` or `schedule`) | Find what fires it: the scheduler's cron or delay, the date field compared with the clock. Write the relative, absolute or recurring anchor (Temporal Event). The code holds no time rule: it is no temporal event; ask, or remove it |
| `no-value` | recomputable | an enum declares no value | Read the code for its constants (the values assigned, compared, or held in a table or a configuration) and write them. None anywhere: ask the expert for the values, or the field takes another type and the enum goes |
| `no-repository` | recomputable | a query states no `reads-from` | Follow the handler to the repository it reads; write `reads-from`, and declare that repository when the file lacks it |
| `no-return` | recomputable | a query states no `returns` | Write the handler's return type through the Type Mapping |
| `no-compensating-command` | recomputable | an `enforcement compensation` names no command | Find the code that repairs the state (a catch, a rollback, a scheduled fix) and name its command; or ask whether the enforcement is `rejection` or `alert` |
| `no-provider` | recomputable | an spi interface names no provider (`describes`) | Find the class that implements the interface in the code; write `describes Provider`, and `described-by` on the provider |
| `opaque` | recomputable | an `opaque` type or expression | §3 |
| `candidate-concept` | testimony | a concept answered below the confidence threshold, or against a fact (an enum answered something else, a value with an identity annotation, a contained entity no field holds) | Open the span and run Decision Test 4; the fact wins over the answer. Ask the expert when the code does not settle it. Then keep or change the kind. Each one is a refactoring note "Concept disagreement" when the code reads otherwise than the business |
| `unowned-operation` | testimony | an operation written in no type that no rule gave an owner; it is not in the file, the finding sits on its module | Choose its owner: the entity or aggregate whose state it changes, or a domain or application service named after the activity; or it is infrastructure (Test 2). Write the operation there from its code. Refactoring material: logic away from the data it works on |
| `misplaced-behaviour` | testimony | an operation owned by a service writes the fields of an entity | Keep the operation where the code has it: the model is faithful. Write the refactoring note (Anemic entity or Transaction script): move the behaviour into the entity |
| `safe-disagrees` | testimony | `safe` answered where the operation, or what it reaches, writes; or `unsafe` where nothing is written and no call leaves the code | Open the operation and look at its writes; the code wins. A write to a cache or a log is infrastructure: `safe` stands, say so in a `// NOTE` |
| `implied-command` | testimony | no type declares this command; an entry point the boundaries file classifies implies it, and its fields are the entry point's parameters | Name it in the business's words (a use-case name a person gave in the workspace first, else ask). Keep the parameters that carry business data and drop the framework ones (request and response objects, the principal or session, model maps, pagination and binding helpers). State its identity (its own `no-identity`), and write the operation that handles it, `"Label" on Command`, in its owner |
| `implied-query` | testimony | the same, for a query | As `implied-command`, then `no-repository` and `no-return` |
| `implied-event` | testimony | an error event no type declares, named by an operation's answer; the text says which line of the code evidences it, if any | A throw site evidences it: keep it and name the business refusal (the exception is often a library one). No line evidences it: open the operation; a refusal that is no throw (a status code, a result value) still counts; nothing in the code refuses → remove the event and the `emits` and `raising` that name it (Test 1) |
| `unraised-event` | testimony | an event type no operation emits or raises | Find who publishes it (a framework publication, a listener, another module); none → a refactoring note "Orphan events", or dead code to confirm with the expert |
| `unanchored-precondition` | testimony | a precondition the answer gave no line for | Find the guard in the operation and anchor it; none → remove it (Test 1), or keep it as `// NOTE: evidenced by test (…)` when a test shows it |
| `unguarded-write` | testimony | an operation writes a field the invariant is over and is not among the operations that enforce it | Decide whether the invariant is real. The write keeps it true (it recomputes the field): resolved, say how in a `// NOTE`. The write can break it: ask the expert whether the rule holds; yes → a refactoring note (the rule is not enforced everywhere), no → remove the invariant |
| `unevidenced-transition` | testimony | no rule of the transition's operation writes the state field | Follow the operation's calls: the write may sit in a helper. None → the transition is the answer's guess: remove it, or ask |
| `unknown-state` | testimony | a state that is no value of the enum its field is typed by | Map it to the enum value it means, or ask; never add an enum value the code does not have. A state that is a combination of fields is an `// UNCLEAR` |
| `unqualified-dependency` | testimony | one context imports another and the contexts file states no pattern for the two | Ask the pattern (`ACL`, `Conformist`, `CS`, `OHS`, `SharedKernel`, `PublishedLanguage`, `Partnership`, `SeparateWays`) and write the `map` entry in the context that depends, `said`. Tell the person to add it to their contexts file too, so that the next lowering carries it |
| `mutual-dependency` | testimony | two contexts import each other, so the imports tell no position | Ask which side is upstream. Refactoring material: break the cycle (invert one dependency, a shared kernel, or one context) |

---

## 5. What the file does not hold

The lowering states what the code model and explain's answers hold, and
nothing more. These you still find in the code (Phase 2), or ask:

- **Not lowered at all:** reactions, temporal events, agreements and
  reconciliations, postconditions, and the steps of an operation (`resolves`,
  `creates`, `sets`, service calls). Phase 2 steps 8 to 12 and 18 to 20.
- **Never stated:** a query's `reads-from` and `returns`, a repository's
  `for` when the answer named no entity, an external event's `from` (the
  findings above);
  an event's `caused-by`; constraints from annotations or validation beyond
  `optional` (Phase 2 step 3); `duplicate detection`; a module's `exposes`,
  `requires`; the `exposes` of an api interface; `requirements-source` and
  `satisfies` (Phase 2 step 22).
- **Left out and counted** in the summary's `not lowered` lines: types
  answered `notDomain` or `unknown`, types and operations with no reading,
  templated accessors, operations of a type not lowered, invariants or state
  machines on a kind that has none, emitted events no type declares. Read
  those counts: a large one is a part of the code nobody explained; read it
  in the source as the manual workflow does.
- **Bounded contexts**, when the header says `// contexts: no contexts file
  was given`: one context, named after the model, holds every module. Propose
  the contexts from Phase 1 step 6. `codegraph domain contexts` has a model
  propose a contexts file from the modules' hints, their imports and the words
  two modules use in two senses: **a paid call** that the user decides, after
  `--estimate` showed its figure; then the file is lowered again with
  `--contexts FILE`. In a discovery workspace this runs through the walk's
  step 6, not from here.
- **Strategic design:** subdomains only come with a contexts file that
  declares them; the context's shortname too. Name the context after the
  domain (not the model's directory) and give it a shortname: the
  requirement ids use it.

---

## 6. The end state

The goal is a **strict** `.domain`.

- **Remove the word `observed`** only when no `opaque` remains and
  `specy validate` reports none of the ten recomputable findings (§4). Then delete every
  remaining `// FINDING:` line (a strict context holds none: the validator
  reports one): each testimony still open goes to `gaps.report`, or to the
  refactoring report when it is refactoring material. Validate again.
- **Until then the file stays `observed`.** Say what is left: the findings by
  code, the `opaque` count, the `claimed` elements nobody confirmed. The
  file is valid as it is: its findings are its distance to strict.
- **Keep the evidence anchors.** Under strict they are optional and their
  form is free; they are the traceability the Output Conventions require.
- **Keep the order** of the lowered file (deterministic, so the next lowering
  diffs cleanly); new elements go where the Output Conventions place them.
- **The refactoring report** is fed by the findings: `misplaced-behaviour`,
  `unowned-operation`, `mutual-dependency`, `unguarded-write`,
  `unraised-event` and `candidate-concept` are its first entries, each with
  its anchor, before the smells of the model itself.

---

## 7. `.meta.json` and the next update

Record under `codegraph` the lowered file you started from:
`"lowered": { "path": ".codegraph/main.domain", "sha256": "…", "summary": ".codegraph/reports/main.domain-summary.txt" }`.

On an update, the new lowering is the delta. Compare its `sha256` with the
recorded one; when it differs, diff `specy/codegraph/lowered.domain` (the
old lowering, §1) against the new one, then replace the base with the new
one. A line added, changed or removed there is a definition
to revisit in `specy/{domain}.domain`; everything else keeps what the expert
confirmed. Lowering again is free, but in a discovery workspace it is the
walk's step 6 that runs it.
