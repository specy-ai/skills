# Codegraph-assisted extraction (architecture)

Load this file when the repository holds a codegraph **discovery workspace**
— `.codegraph/discovery.json` at its root, written by the `codegraph`
plugin's discovery walk — and its step 2 (`steps.boundaries`) is `done`. The
walk has already measured how the code is cut: the module graph, the modules
the code references and does not declare, the annotations, the entry points
and where each chain leaves the code. Those are the **candidates** this skill
starts from instead of reading every file. The source stays the last word:
every row names an entity id, and every entity has a file and a line.

You **read** the workspace and never write in it. Your outputs stay in
`specy/`, as always. Nothing here runs the analyzed project's code, and
nothing here calls a model provider.

---

## 1. What the workspace holds

Paths are relative to `.codegraph/`. `<root>` is a source root's short name,
from `corpus.roots[].name` (`main`); a test root is never architecture.

| File | What it is | Weight |
|---|---|---|
| `discovery.json` | the state: `corpus.roots` (source roots and their models), `corpus.excluded` (generated, vendored: never an element), `steps.boundaries.findings` (`moduleMap`, `style`, `checks`, `stack`, `outbound`, `inbound`), `steps.stimuli.findings` when step 4 ran, `questions` | each finding has a `kind` and an `anchor`: `declared` is a fact, `derived` a stated reading, `said` what a person said |
| `reports/<root>.modules.csv`, `<root>.modules.puml` | the module dependency graph of the code, stubs left out | fact (`declared` edges folded to modules) |
| `queries/06-external-modules.json` | the modules the code references and does not declare, by references; `own` = 1 is a name filed in the code's own package, not a library | fact |
| `queries/07-module-reach.json` | which module of the code reaches which external module, and how often | fact |
| `queries/08-annotations.json`, `09-*.json` | the annotation census, and the uses of named lists (HTTP, messages, timers, persistence) with their written arguments (route paths) | fact |
| `reports/<root>.wiring.json` | Spring only: stereotypes, entry points, injection candidates | inference from annotations (`derived`, `dynamic-candidate`) |
| `queries/12-entry-points.json`, `13-entry-point-kinds.json` | step 4: every entry point with the layer that found it and its kind of stimulus (`inbound command`, `inbound query`, `inbound request`, `external event`, `internal event`, `temporal`, `lifecycle`, `framework callback`); a NULL stimulus is unclassified | `derived` from a table of names |
| `queries/14-chains.json` | step 4: per entry point, the types its chain reaches, with `external` = 1 for the exit points | fact on `candidates=0`; `14-chains-candidates.json` adds inferences |

Read the JSON files with your file tool; each `codegraph.queryResult/1` file
is `columns` and `rows`, a row an array in column order.

---

## 2. From the walk to `.arch` candidates

| Walk | `.arch` candidate | Confirm with |
|---|---|---|
| a source root with a build file of its own (`corpus.roots`) | one `container` of the `system` | the build file, the deployment descriptors (Test 1) |
| a module of the module map, or a group of modules the `style` finding names (by feature, by layer) | a `component` of that container | the module map's edges: a component's dependencies are its `requires` |
| `inbound` (controllers, listeners, jobs) and step 4's `inbound *` rows | a **provided** port, its operations the entry points; a route path from `09-inbound-http.json` is the operation's binding | the annotation's written arguments |
| step 4's `external event` rows (listeners) | a `channel` subscription | the listener's topic or queue argument |
| step 4's `temporal` rows | a scheduled trigger of the component | the schedule argument |
| `outbound`: an I/O library reached from a module (JDBC, JPA, an HTTP client, a message producer) | a **required** port, and behind it an `externalSystem` or a data container | `07-module-reach.json`: which component reaches it |
| step 4's exit points (`external` = 1 in `14-chains.json`), outside the language's own library | where a use case leaves the system: the connector a required port is wired to | the chain's last type of the code |
| a framework the `stack` finding names (Spring, ASP.NET Core) | `technology` of the container, never an element | — |

Rules that follow:

- **A library is not a system.** An external module is technology unless the
  code reaches a remote thing through it: a database, a broker, another
  service. Only then is there an `externalSystem` or a data container, and
  it is named from the configuration (a URL, a topic, a datasource), never
  from the library's package.
- **`own` = 1 rows are not external.** They are names the extractor could not
  resolve, filed in the code's own package.
- **Unclassified entry points are not ports.** A NULL stimulus is a method
  nothing in the code calls; a person decides.
- **The walk's checks are evidence for the style, not the architecture.** A
  `checks` finding that failed (a dependency against the claimed direction, a
  cycle across layers) is a `// NOTE:` on the components it concerns.
- **Excluded paths** (`corpus.excluded`) yield no element.
- **What a person said** (`said` findings, `questions` answered) overrides a
  candidate; quote it in a `// NOTE:`.
- **Who calls this system** is not in the code. When `questions` holds it
  open, the inbound side of the context view stays a `// UNCLEAR`.

Every element still passes the four Decision Tests. `// source:` uses the
entity's file from the model (`.codegraph/<root>.jsonl` anchors, relative to
the source root) or the saved file a candidate came from.

---

## 3. Without a workspace

The walk is the `codegraph` plugin's (`/codegraph:discover`): steps 1 and 2
take seconds and cost nothing. When the user runs it, this file applies. When
they do not, read the source as before; never run the walk's commands on
their behalf without saying so, and never install anything.
