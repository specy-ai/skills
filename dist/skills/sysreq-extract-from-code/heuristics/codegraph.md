# Codegraph-assisted extraction (requirements)

Load this file when the repository holds a codegraph **discovery workspace**
— `.codegraph/discovery.json` at its root, written by the `codegraph`
plugin's discovery walk — and its step 4 (`steps.stimuli`, "stimuli and
flows") is `done`. The walk has already listed what the system reacts to and
walked the call chain behind each reaction. That inventory is the **list of
triggers** this skill starts from, and each chain is the code one requirement
describes. The source stays the last word: every row names an entity id, and
every entity has a file and a line.

You **read** the workspace and never write in it. Your outputs stay in
`specy/`, as always. Nothing here runs the analyzed project's code, and
nothing here calls a model provider.

---

## 1. What the workspace holds

Paths are relative to `.codegraph/`. Each `queries/*.json` file is a
`codegraph.queryResult/1`: `columns` and `rows`, a row an array in column
order. Read them with your file tool.

| File | Columns | What it is |
|---|---|---|
| `discovery.json` | — | `steps.stimuli.findings`: `inventory` (entry points by kind), `chains` (the chains read, in depth order, with their exits), `useCases` (groups of chains, each with a name — `said` when a person gave it, proposed otherwise), `residue`; `corpus.excluded`; `questions` |
| `queries/12-entry-points.json` | `entry_point`, `kind`, `layer`, `evidence`, `stimulus`, `calls`, `arguments` | every entry point, the layer that found it (`annotation`, `supertype`, `type name`, `by hand`, `no caller`), the name that found it, its kind of stimulus, and the annotation's written arguments (a route path, a topic, a schedule) |
| `queries/14-chains.json` | `entry_point`, `type`, `external`, `depth`, `file` | per entry point, the types its chain reaches, nearest first; `external` = 1 is an exit point. On declared facts; `14-chains-candidates.json` adds inferences |
| `queries/15-chain-ranking.json` | `entry_point`, `types`, `exits`, `depth`, `hotspots` | the chains ranked by the hotspots they cross |
| `queries/16-chain-groups.json` | `group_of`, `entry_points`, `entry_point`, `types` | which chains form one candidate use case |
| `queries/19-reach-N.json` | `id`, `external`, `depth` | one chain at the level of operations and fields, for the chains read |
| `<root>.domain-facts.json`, when step 6 ran | — | per type, every operation's invocations, accesses and **throw sites** with file and line |

---

## 2. Which chains

**Only the chains the person chose.** In order:

1. the use cases a person named or picked: `useCases` findings of kind
   `said`, and the chains of their groups (`16`);
2. otherwise, ask: propose the chain to read first (the first row of `15`
   that is a command, a query, a request or an event) and the three largest
   groups, each with its proposed name, and wait for the choice;
3. nobody to ask: those, and say in the summary that the scope is the walk's
   proposal, not a choice.

A chain outside the choice is listed in the summary as not extracted, never
silently dropped.

---

## 3. From a chain to EARS

One requirement per chain, from its entry point; more only where the chain
shows a guard (an unwanted-behaviour requirement) or a state (a state-driven
one).

| Stimulus kind (`12`, column `stimulus`) | EARS pattern | Trigger |
|---|---|---|
| `inbound command`, `inbound query`, `inbound request` | event-driven | "When {the actor} {does what the use case is named}" — the route path from `arguments` places it |
| `external event` | event-driven | "When {the event} is received" — the topic or queue from `arguments` |
| `internal event` | event-driven | "When {the event} occurs" |
| `temporal` | event-driven | "When {the schedule} elapses" — the schedule from `arguments` |
| `lifecycle`, `framework callback` | none of its own | an implementation detail (Test 2): fold what it does into the requirement of the chain that needs it |
| NULL (unclassified) | none | not a trigger until a person says so |

The **response** is what the chain reaches: the types in depth order, then
its exit points (`external` = 1, outside the language's own library) — a
store written, a message sent, a system called. Read the entry point's
source and the types the chain reaches to state it; the chain says where to
look, not what to write.

**Guards.** A throw site in an operation the chain reaches (the dossier's
`throws`, with its file and line) is an unwanted-behaviour candidate: "If
{the condition}, then the system shall {refuse, with what}". State the
condition from the guard clause, never from the exception's name.

**Names.** A use case's `said` name is the business language of the trigger.
A proposed name stays proposed: `// NOTE: use-case name proposed by the
discovery walk, not confirmed`.

**Sources.** `// source:` is the entry point's file and line, from the model
(`.codegraph/<root>.jsonl`, relative to the source root) or the dossier.

**Excluded paths** (`corpus.excluded`) yield no requirement. **What a person
said** (`said` findings, answered `questions`) overrides a reading; quote it.
A chain that doubles with the candidates (`14-chains-candidates.json`) goes
through an implementation chosen at runtime: say which one the requirement
assumes, or write `// UNCLEAR`.

---

## 4. Without a workspace

The walk is the `codegraph` plugin's (`/codegraph:discover`): steps 1 to 4
take seconds and cost nothing. When the user runs it, this file applies. When
they do not, locate the handlers as before; never run the walk's commands on
their behalf without saying so, and never install anything.
