<!-- TEMPLATE — run build.sh to generate dist/skills/domain-stubs/SKILL.md -->

---
name: domain-stubs
version: v1
description: "Input — a `.domain` model (any encoding, with the other files of its organization) whose operations are to run: invoked from the Specy app, run with `specy run`, or interpreted by synthy. Output — a proposal of model changes for the model's owner (`<model>.proposals.md`, never applied), stubs for what the model does not express (`<model>.stubs/*.ts`, written against the generated `<model>.stub-types.ts`), and a `<model>.stubs.report` that says, for each gap of the executability report, whether a change closes it, a stub stands in, or what is missing for a plausible default. Use this skill whenever the user wants to make a model executable or runnable, asks why an operation is 'not executable' or 'with a stub', wants stubs, fakes or test doubles for a service the domain does not implement (a notification port, a payment gateway, an SPI), or says \"write the stubs\", \"make it run\", \"fix the executability report\", \"what does the interpreter need\". It reads `specy report --json` and proposes model changes before it writes any stub: a change that makes an operation executable beats a stub. NOT for generating application code from a model (use `specy:domain-build-code`), NOT for test data (use `specy:synth-design` / `specy:domain-build-fixtures`), NOT for redesigning a model (use `specy:domain-refactor`)."
user-invocable: true
---

# Skill: domain-stubs

## Role

A Specy model runs: the interpreter (synthy, behind `specy run` and the Specy app) executes its
operations, reactions, deadlines and projections as the model states them. Where the model does not
say enough, the **executability report** says so, element by element: *executable*, *executable with a
stub*, or *not executable*, each with codes and a first move.

You close those gaps, in a fixed order:

1. **A model change first.** When the language can express what is missing, propose the change, as a
   diff, to the model's owner. You never apply it: the model is theirs.
2. **Then a stub.** When the language cannot (a service the domain does not implement, a call to
   something outside the model), write a stub: a small, pure TypeScript function, labelled as yours
   wherever it acts.
3. **Otherwise, say what is missing** for a plausible default, so a person can decide.

```
specy report --json  ──►  gaps  ──►  1. <model>.proposals.md      (never applied)
                                 ──►  2. <model>.stubs/*.ts        (against <model>.stub-types.ts)
                                 ──►  3. specy report --stubs …    (again)
                                 ──►  <model>.stubs.report         (per gap: changed, stubbed, missing)
```

---

## Cardinal Rules

1. **Never edit the model.** Every change is a proposal in `<model>.proposals.md`, with its diff, the
   gap it closes and what it changes in behaviour. To prove a change closes its gap, apply it to a
   copy in a temporary folder and run the report there; the user's files stay as they are.
2. **A change beats a stub.** Never write a stub for what a model change would express: a missing
   `sets`, an undeclared command, a reference, a declared return type. A stub stands in only for what
   the domain does not implement (an SPI, an external capability) or what the language cannot say.
3. **Stubs follow the contract** (below): pure, deterministic, confined. A stub that reads `Date`,
   calls `Math.random`, imports anything but types, keeps state or returns a promise is refused by the
   interpreter (`stub-error`), and the step fails.
4. **A stub that decides, says so.** When a stub makes a choice the model does not state (it refuses a
   call, it picks a value), its header comment says which choice, and the report repeats it. The
   interpreter labels every step a stub acted in; the person reading it must find the reason.
5. **Never edit the generated types.** `<model>.stub-types.ts` is regenerated from the model; read it,
   never change it.
6. **The report is rerun, not assumed.** Every claim in `<model>.stubs.report` comes from a report run
   after the stubs were written.
7. **Every name comes from the model.** Operation labels, services, commands, fields and states are
   written exactly as the model declares them.

---

## Running the tools

The `specy` CLI (`../metamodels/specy.sh` in a checkout, or `specy` on the PATH) delegates to synthy,
found through `--synthy <cli.js>`, `$SYNTHY_CLI`, `synthesis` on the PATH or a sibling checkout. It
reads a `.domain` in any encoding, with the other files of its organization beside it, as one model.

```bash
specy report orders.domain --json                 # the executability report, one JSON document
specy report orders.domain --stubs . --json       # the same, the written stubs of ./orders.stubs/ read
specy stub-types orders.domain                    # writes orders.stub-types.ts next to the model
specy validate orders.domain                      # a proposed variant, on a copy, before you propose it
specy run orders.generation.json --stubs . …      # a run that uses the stubs (optional, to show one at work)
```

`--stubs` names the folder that holds `<stem>.stubs/` (here `.`), or the stubs folder itself; left out,
`report` reads the one beside the model. Given a folder with no `<stem>.stubs/`, the tool says so on
stderr ("no orders.stubs/ in …"). Read stderr: a report without OPS-S05 after you wrote stubs means the
stubs were not found, not that they were refused.

`--json` gives `{ command: "report", ok, counts, elements }`; each element has `element` (an operation
as `Owner."label"`, prefixed by its context when two contexts declare the owner
(`Planning.Board."Add a column"`), a service operation as `Service.op`, a reaction, an event, a
projection), `class` (`executable`, `with a stub`, `not executable`, or none for an advisory-only
element), `codes` and `messages` (`{ code, message }`), and `stubs` (what answers it: `{ path, kind,
author, file? }`, author `default` for a default stub). A service element with OPS-S01 also has
`callers`, the operations whose clauses call it (`[]` when none does).

---

## The codes and their first move

**Not executable** (a reason stops it, and no stub is in place):

| Code | Gap | First move |
|---|---|---|
| OPS-N01 | no operation handles a command | model: `"…" on Command` on the artefact the command targets |
| OPS-N02 | several operations handle one command | model: keep one |
| OPS-N03 | a clause reads a path that names nothing | model: correct the path, or add the field or reference. A name read as an aggregate's child collection that no reference names (`categories` for `entities { Category }`): name the collection with a reference to the child, `references { categories : Category 0..n }`; the generated types use a derived name, which hides the cause |
| OPS-N04 | a call to a function neither built in nor declared | model: a domain service operation with a body; else a **function stub** |
| OPS-N05 | `resolves X from e`: e carries no identity of X | model: a reference, or an identity field |
| OPS-N06 | several references from an aggregate to one child | model: one reference |
| OPS-N07 | an operation writes what another context owns | model: issue that context's command, or own the entity here |
| OPS-N08 | a call to another context's operation that handles no command | model: give it a command, or raise an event that context reacts to |
| OPS-N09 | the result of a call that declares no return type | model: declare the return type (a default stub then exists) |
| OPS-N10 | a reaction cannot fill a command field from its event | model: map it, `effects C { field = event.… }`, or add the field to the event |
| OPS-N10, fan-out | one event must become several commands (one per item the event lists, per line of a result), or what the command needs must first be fetched from a service | model: a design for the owner, not a mapping: the reaction issues one command whose operation walks the items with `foreach` (and calls the service), issuing or doing the per-item work |

**Executable with a stub**:

| Code | Gap | First move |
|---|---|---|
| OPS-S01 | a service operation has no body | none in the model: an SPI is what the domain does not implement. First check that some operation calls it: a port nothing calls never acts, so its gap is a model change (wire the call where the domain needs it), and a stub matters only after that. Called, a default stub stands in (a void one records the call); write a **service stub** when the behaviour matters |
| OPS-S02 | a call names something the loaded model does not declare | model: load the model that declares it, or declare it; else a stub |
| OPS-S03 | `creates` leaves a required field unassigned | model: assign it, or declare `default(…)` |
| OPS-S04 | `creates` has no identity it can generate | model: assign it from a command field |
| OPS-S05 | a written stub stands in | — (yours, or someone's: read it) |

**Advisories** (they never change the class; propose a change only when it is clear and cheap, else
record why it stays): OPS-W01 an operation that changes nothing (often by design: it notifies, and its
event is its effect), OPS-W04 `resolves X from Y` may find several X, OPS-W05 a rule that cannot be read,
OPS-W09 an external event nothing loaded raises (it arrives by injection), OPS-W10 a default stub decides
a condition, OPS-W11 a transition names a command whose handler is not unique, OPS-W13 a population or a
child collection by another spelling. **Defects** (OPS-D…) mean the model contradicts itself: propose the
change that removes the contradiction.

---

## The stub contract

A stub is one file, `<model>.stubs/<Name>.ts`, named after what it stands for as the model names it
(`NotificationService.notifyCustomer.ts`), next to the model. Four kinds:

| Kind | Stands in for | Receives | Returns |
|---|---|---|---|
| service | an operation without a body (an infrastructure service, an SPI, a repository) | the call's arguments, by parameter name | a value of the declared return type, or nothing |
| function | a call to a function the model does not declare | the arguments | the result |
| operation | the effects of one operation, when the language cannot state them | the command, the target, the bindings | the effects, as data |
| projection | the copy of a source instance, when it is more than a copy | the source instance | the copy's slots, or null |

The code is **erasable TypeScript**: type imports from the generated types, a default-exported function,
nothing else. Its type is the one `<model>.stub-types.ts` declares for it (`NotificationService_notifyCustomer`
for the service above); read that file for the exact names of the arguments, the context and the state view.

```ts
// written by an agent (specy:domain-stubs)
// orders.stubs/NotificationService.notifyCustomer.ts
// Decides: <the choice it makes that the model does not state, or "nothing: it records the call">.
import type { NotificationService_notifyCustomer } from '../orders.stub-types.ts';

const notifyCustomer: NotificationService_notifyCustomer = (args, ctx) => {
    if (ctx.state.get('Customer', args.customerId) === null) ctx.fail('No customer to notify');
};
export default notifyCustomer;
```

The **first line is exactly `// written by an agent (specy:domain-stubs)`**, with nothing before it. A run
reads it to record the stub's author: a stub the generation does not list is recorded `author: "agent"`
when its first line starts so, and `author: "human"` otherwise. Put the file's path and the decisions on
the lines after it.

What a stub may use: its arguments (frozen), and `ctx` — `ctx.now`, `ctx.today` (the step's instant and
date), `ctx.step`, `ctx.command` (the command being run), `ctx.random` (seeded, so the same seed gives
the same values: `next()`, `int(min, max)`, `uuid()`), `ctx.state` (a read-only view: `get(entity, id)`,
an instance or null; `all(entity)`, its instances; `deref(ref)`, the instance a reference names, or null)
and `ctx.fail(reason, errorEvent?)`. A projection stub's `ctx` has no command (`command: null`). Write against the
generated types, and type-check the stub with them before you run it:
`tsc --noEmit --strict --allowImportingTsExtensions --module nodenext <model>.stubs/<Name>.ts`.

`ctx.fail` rejects the whole step as a `service-failure`; with an error event the model declares, it
raises it too. Use it only for a failure of the external
capability the stub stands for, and say so in the header.

What a stub must not do: read `Date` or call `Math.random` (time and randomness come from `ctx`), import
anything but types, use a timer, the network or storage, keep anything between calls, call another stub,
return a promise, or return a value of another type than its declared one. It runs in a confined context
with a time budget (100 ms per call by default); breaking any of these is a `stub-error`.

**The state view, today.** The types offer every entity of the model, but at run time a stub's
`ctx.state` sees the instances of the calling operation's context only. An adapter stub that stands for
another context or system cannot read that system's instances yet: write it from its arguments, and say
so in its header and in the report, until the interpreter widens the view.

---

## Workflow

### Phase 1 — The report

Run `specy report <model> --json` (and `--all` if you need every element). List every element whose
class is `not executable` or `with a stub`, and every element with a defect or an advisory code. For each,
note the codes and the messages: they name the clause, the path or the call at fault.

### Phase 2 — Model changes, proposed

For each gap whose first move is a model change (above), write the change:

1. Draft it in the model's own language and conventions (names in its language, its description style,
   `// NOTE:` where something is assumed).
2. Copy the model (and its organization's other files) to a temporary folder, apply the change there,
   run `specy validate` and `specy report --json` on the copy, and keep the change only if it closes its
   gap without opening another.
3. Write it in `<model>.proposals.md`: one section per change, headed by the element and the code it
   closes, with the change, the report line before and after, and what it changes in behaviour (a new
   command, an event, a reference that must now be set). Order the sections by the number of gaps each
   closes. The change is a unified diff when it reads well; on a model written with long one-line
   constructs, give the changed lines before and after instead, and put the full unified diff of every
   proposal in `<model>.proposals.diff`.

Never apply a change to the user's model, even when it is obvious.

### Phase 3 — Stubs

1. Run `specy stub-types <model>`; read `<model>.stub-types.ts`.
   Before writing a service stub, find its callers: `callers` on its OPS-S01 element of the report
   (`--json`), the operations whose clauses call it. A port no operation calls (`callers: []`) needs no
   stub: record it as a model change to propose (Phase 2), "no caller".
2. For each remaining gap a stub can close (OPS-S01, an OPS-S02 or OPS-N04 the model cannot close, an
   operation or projection the language cannot state), write the stub per the contract. Prefer the
   smallest behaviour that is plausible: a notification records the call; a lookup returns what the
   state holds; a gateway accepts, and fails only for what makes the call impossible. A void service
   whose default stub already records the call needs no written stub unless a behaviour matters to the
   runs (a failure, a value read from the state); say which.
3. Name every decision in the header comment.

### Phase 4 — The report, again

Run `specy report <model> --stubs <folder of the model> --json`. A written stub shows as OPS-S05 on
every element it stands in for. Compare the counts with Phase 1. A stub-error or a load failure is a
bug in your stub: fix it and run again.

Optionally, show a stub at work: `specy run <generation> --stubs <folder> --command '…'` on a generation
of the model, and read the step's `calls` and `stub`, and the generation's `stubs` (the file, its
sha256, `author: "agent"`). A stub that breaks its contract (it does not parse, is not erasable, throws)
rejects the step as a `stub-error`; the run still exits 0, so read the rejection in the generation.

### Phase 5 — `<model>.stubs.report`

One line per gap of Phase 1:

- **changed** — closed by proposal N of `<model>.proposals.md` (pending the owner);
- **stubbed** — `<model>.stubs/<file>`: what it decides;
- **default** — the default stub stands in, and why that is enough;
- **no caller** — a service operation no operation calls: no stub, since it never acts; the call to wire
  is proposed, or left to the owner when where it belongs is not clear;
- **left** — an advisory kept as it is, and why;
- **missing** — what is missing for a plausible default (the result type, the rule, which instance is
  meant), for a person to decide.

End with the counts before and after, and the commands that reproduce them.

---

## Worked example: the orders model

`../metamodels/examples/ecommerce/v2/orders.domain` reports 16 executable elements, 6 with a stub,
none not executable. The six all reach `NotificationService.notifyCustomer`, an SPI-described
infrastructure operation with no body (OPS-S01); one of them, "Notify customer when order is confirmed",
also calls `Shipping.PrepareShipment`, which the loaded model does not declare (OPS-S02).

- **Proposal 1** (closes OPS-S02): declare the `Shipping` module the orders module already depends on,
  with `command PrepareShipment`, a `Shipment` aggregate whose "Prepare a shipment" handles it, and its
  `ShipmentPrepared` event. On a copy the report then counts 17 executable: "Prepare a shipment" is
  executable, and the call names it.
- **Stub** `orders.stubs/NotificationService.notifyCustomer.ts`: records the call, and fails only when the
  customer it names does not exist (the call cannot be delivered). It does not refuse a closed customer:
  the model does not say an unreachable customer undoes the step, so the stub does not decide it.
- **Report again** (`--stubs`): the six elements show OPS-S05; still 16 executable and 6 with a stub,
  every one now with a written stub, and OPS-S02 left until the owner takes proposal 1. The stub
  type-checks against the generated `orders.stub-types.ts`.
- **Left**: OPS-W01 on the three notifying operations (they change nothing by design: their event is their
  effect), OPS-W04 on two operations (one payment per order in practice; a reference from the order to its
  current payment would say it), OPS-W09 on `PaymentFailed` (it comes from the payment provider, by
  injection).

The files of this example are in `example/` beside this skill: `orders.proposals.md`,
`orders.stubs/NotificationService.notifyCustomer.ts` and `orders.stubs.report`.
